import { randomUUID } from 'node:crypto';
import { mkdir, readFile, unlink, writeFile } from 'node:fs/promises';
import { join } from 'node:path';
import { createInterface } from 'node:readline';
import { pathToFileURL } from 'node:url';

const uuid = /^[0-9a-f]{8}(?:-[0-9a-f]{4}){3}-[0-9a-f]{12}$/i;
const deny = (message) => ({ behavior: 'deny', message });

function textOf(message) {
  return (Array.isArray(message?.content) ? message.content : [])
    .filter((part) => part.type === 'text').map((part) => part.text).join('\n\n');
}

export function createBridge({ sdk, cwd, stateDir, emit }) {
  let sessionId, reserved, running, messageId;
  let replyText = '', status = 'idle';
  const pending = new Map();
  const changed = () => emit({ method: 'changed' });
  const reservation = (id) => join(stateDir, `${id}.unstarted`);

  async function canUseTool(tool, input, { signal }) {
    if (signal?.aborted) return deny('The turn was interrupted');
    const id = randomUUID();
    const questions = tool === 'AskUserQuestion' ? input.questions : null;
    if (questions && (!Array.isArray(questions) || !questions.length)) return deny('Invalid questions');
    const detail = questions ? {
      title: 'Claude questions',
      fields: questions.map((question, i) => ({
        key: `q${i}`,
        type: question.multiSelect ? 'multiselect' : 'string',
        title: question.header || 'Question',
        description: question.question,
        options: (question.options || []).map(({ label, description }) => ({ value: label, label, description })),
        custom: !question.multiSelect,
      })),
    } : {
      action: tool,
      resources: [typeof input.command === 'string' ? input.command : JSON.stringify(input)],
    };
    const request = { id, kind: questions ? 'question' : 'permission', detail };
    return new Promise((resolve) => {
      function finish(decision) {
        pending.delete(id);
        signal?.removeEventListener('abort', aborted);
        resolve(decision);
        changed();
      }
      function aborted() {
        finish(deny('The turn was interrupted'));
      }
      pending.set(id, { request, finish, questions, input });
      signal?.addEventListener('abort', aborted, { once: true });
      emit({ method: 'changed', params: { request } });
    });
  }

  async function run(text, first) {
    const options = {
      cwd,
      ...(first ? { sessionId } : { resume: sessionId }),
      settingSources: ['user', 'project', 'local'],
      includePartialMessages: true,
      canUseTool,
    };
    async function* input() {
      yield { type: 'user', session_id: sessionId, parent_tool_use_id: null, message: { role: 'user', content: text } };
    }
    let streamedId;
    try {
      for await (const msg of sdk.query({ prompt: input(), options })) {
        if (msg.type === 'system' && msg.subtype === 'init' && msg.session_id !== sessionId) {
          throw new Error('Claude session initialization returned a different session');
        }
        if (msg.type === 'stream_event' && !msg.parent_tool_use_id) {
          const event = msg.event;
          if (event.type === 'message_start') streamedId = event.message.id;
          if (streamedId && event.type === 'content_block_delta' && event.delta.type === 'text_delta') {
            if (messageId !== streamedId) replyText = '';
            messageId = streamedId;
            replyText += event.delta.text;
            emit({ method: 'delta', params: { message_id: messageId, text: event.delta.text } });
          }
        } else if (msg.type === 'assistant' && !msg.parent_tool_use_id) {
          const text = textOf(msg.message);
          if (text) {
            replyText = text;
            messageId = msg.message.id || msg.uuid;
            changed();
          }
        } else if (msg.type === 'result') {
          status = msg.subtype === 'success' && !msg.is_error ? 'succeeded' : 'failed';
          if (status === 'failed' && !replyText) replyText = 'Claude did not complete the turn. Check its CLI setup and authentication.';
          break;
        }
      }
    } catch {
      status = 'failed';
      replyText = 'Claude could not run the turn. Check the Agent SDK installation and backend authentication.';
    } finally {
      if (status === 'running') status = 'interrupted';
      for (const { finish } of pending.values()) finish(deny('The turn ended'));
      running = undefined;
      changed();
    }
  }

  async function handle(method, params) {
    if (method === 'create' || method === 'resume') {
      if (sessionId) throw new Error('Claude helper already has a session');
      if (method === 'create') {
        const id = randomUUID();
        await mkdir(stateDir, { recursive: true, mode: 0o700 });
        await writeFile(reservation(id), cwd, { flag: 'wx', mode: 0o600 });
        reserved = true;
        sessionId = id;
      } else {
        const id = params.sessionId;
        if (!uuid.test(id)) throw new Error('Invalid Claude session ID');
        const info = await sdk.getSessionInfo(id, { dir: cwd });
        if (!info) {
          const original = await readFile(reservation(id), 'utf8').catch(() => undefined);
          if (original !== cwd) throw new Error('Claude session is missing from the bound worktree');
          reserved = true;
        } else {
          if (info.cwd !== cwd) throw new Error('Claude session does not match the bound worktree');
          const history = await sdk.getSessionMessages(id, { dir: cwd });
          for (const item of history.reverse()) {
            if (item.type !== 'assistant' || item.parent_tool_use_id) continue;
            const text = textOf(item.message);
            if (text) {
              replyText = text;
              messageId = item.uuid;
              break;
            }
          }
        }
        sessionId = id;
      }
      return { session_id: sessionId, worktree: cwd };
    }
    if (!sessionId) throw new Error('Claude helper has no bound session');
    if (method === 'snapshot') return {
      status: pending.size ? 'waiting' : status,
      reply_text: replyText,
      message_id: messageId,
      requests: [...pending.values()].map(({ request }) => request),
    };
    if (method === 'prompt') {
      if (running || status === 'running') throw new Error('Claude is already running');
      if (typeof params.text !== 'string' || !params.text.trim()) throw new Error('An explicit prompt is required');
      status = 'running';
      const first = reserved;
      if (first) {
        try {
          await unlink(reservation(sessionId));
        } catch {
          status = 'failed';
          throw new Error('Could not validate the unstarted Claude session');
        }
        reserved = false;
      }
      changed();
      running = Promise.resolve().then(() => run(params.text, first));
      return {};
    }
    if (method === 'reply') {
      const entry = pending.get(params.requestId);
      if (!entry) throw new Error('Claude request is no longer pending');
      if (!entry.questions) {
        if (params.answer === 'once') entry.finish({ behavior: 'allow', updatedInput: entry.input });
        else if (params.answer === 'reject') entry.finish(deny('The user declined this request'));
        else throw new Error('Unsupported Claude permission decision');
      } else {
        const answers = Object.fromEntries(entry.questions.map((question, i) => {
          const value = params.answer?.[`q${i}`];
          if (question.multiSelect ? !Array.isArray(value) || !value.length : typeof value !== 'string') {
            throw new Error('Claude question has no answer');
          }
          return [question.question, Array.isArray(value) ? value.join(', ') : value];
        }));
        entry.finish({ behavior: 'allow', updatedInput: { ...entry.input, answers } });
      }
      return {};
    }
    throw new Error('Unsupported Claude bridge method');
  }

  return { handle, wait: () => running };
}

if (process.argv[1] && import.meta.url === pathToFileURL(process.argv[1]).href) {
  const emit = (msg) => process.stdout.write(`${JSON.stringify(msg)}\n`);
  const sdk = await import('@anthropic-ai/claude-agent-sdk').catch(() => null);
  const bridge = sdk && createBridge({ sdk, cwd: process.cwd(), stateDir: process.argv[2], emit });
  const lines = createInterface({ input: process.stdin, crlfDelay: Infinity });
  lines.on('line', async (line) => {
    let request;
    try {
      request = JSON.parse(line);
      if (!bridge) throw new Error('Claude Agent SDK is missing. Install the optional AgentNote helper dependencies.');
      const result = await bridge.handle(request.method, request.params || {});
      emit({ id: request.id, result });
    } catch (error) {
      if (request?.id != null) emit({ id: request.id, error: { message: error.message } });
    }
  });
  lines.on('close', () => process.exit(0));
}

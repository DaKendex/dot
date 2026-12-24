import assert from 'node:assert/strict';
import { mkdtemp, rm } from 'node:fs/promises';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import test from 'node:test';
import { createBridge } from '../agent-note-claude/bridge.mjs';

test('Claude requests are explicit, scoped and never write persistent permission rules', async () => {
  const stateDir = await mkdtemp(join(tmpdir(), 'agent-note-claude-'));
  const cwd = '/fixture/task';
  const events = [];
  const decisions = [];
  const sdk = {
    getSessionInfo: async () => undefined,
    async *query({ prompt, options }) {
      for await (const message of prompt) assert.equal(message.message.content, 'hello');
      yield { type: 'system', subtype: 'init', session_id: options.sessionId };
      decisions.push(await options.canUseTool('Bash', { command: 'pwd' }, {}));
      decisions.push(await options.canUseTool('AskUserQuestion', {
        questions: [{ question: 'Which?', header: 'Choice', options: [{ label: 'A' }, { label: 'B' }] }],
      }, {}));
      yield { type: 'assistant', uuid: 'reply', message: { content: [{ type: 'text', text: 'Hi' }] } };
      yield { type: 'result', subtype: 'success' };
    },
  };
  const queue = [];
  const waiters = [];
  const emit = (event) => {
    events.push(event);
    if (event.params?.request) {
      if (waiters.length) waiters.shift()(event.params.request);
      else queue.push(event.params.request);
    }
  };
  const request = () => queue.length ? Promise.resolve(queue.shift()) : new Promise((resolve) => waiters.push(resolve));
  try {
    const bridge = createBridge({ sdk, cwd, stateDir, emit });
    const session = await bridge.handle('create', {});
    const reopened = createBridge({ sdk, cwd, stateDir, emit });
    await reopened.handle('resume', { sessionId: session.session_id });
    assert.equal((await reopened.handle('snapshot', {})).status, 'idle');
    const wrong = createBridge({ sdk, cwd: '/wrong', stateDir, emit });
    await assert.rejects(wrong.handle('resume', { sessionId: session.session_id }), /worktree/);
    await reopened.handle('prompt', { text: 'hello' });
    const permission = await request();
    assert.equal(permission.detail.resources[0], 'pwd');
    assert.equal((await reopened.handle('snapshot', {})).status, 'waiting');
    await assert.rejects(reopened.handle('reply', { requestId: 'stale', answer: 'once' }), /pending/);
    await reopened.handle('reply', { requestId: permission.id, answer: 'once' });
    const question = await request();
    assert.notEqual(question.id, permission.id);
    await assert.rejects(reopened.handle('reply', { requestId: permission.id, answer: 'once' }), /pending/);
    await reopened.handle('reply', { requestId: question.id, answer: { q0: 'A' } });
    await reopened.wait();
    assert.deepEqual(decisions, [
      { behavior: 'allow', updatedInput: { command: 'pwd' } },
      { behavior: 'allow', updatedInput: { questions: [{ question: 'Which?', header: 'Choice', options: [{ label: 'A' }, { label: 'B' }] }], answers: { 'Which?': 'A' } } },
    ]);
    assert.equal((await reopened.handle('snapshot', {})).reply_text, 'Hi');
  } finally {
    await rm(stateDir, { recursive: true, force: true });
  }
});

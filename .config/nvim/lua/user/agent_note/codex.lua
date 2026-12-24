local M = {}

local live = {}

local function emit(state, event)
  for listener in pairs(state.listeners) do
    listener(event)
  end
end

local function snapshot(state)
  return {
    status = #state.pending > 0 and "waiting" or state.status,
    requests = vim.deepcopy(state.pending),
    reply_text = state.text,
    message_id = state.message_id,
  }
end

local function set_message(state, id, text, incremental)
  if incremental and state.message_id == id then
    state.text = state.text .. text
  else
    state.text = text
  end
  state.message_id = id
end

local function receive(state, message)
  local method, p = message.method, message.params or {}
  if p.threadId ~= state.id then
    if message.id and method then
      state.client.respond(message.id, nil, { code = -32601, message = "Unsupported request" })
    end
    return
  end
  if message.id then
    local kind, detail
    if method == "item/tool/requestUserInput" then
      kind, detail = "question", { title = "Codex questions", fields = {} }
      for _, q in ipairs(p.questions or {}) do
        local options = {}
        for _, opt in ipairs(type(q.options) == "table" and q.options or {}) do
          options[#options + 1] =
            { value = opt.label, label = opt.label, description = opt.description }
        end
        detail.fields[#detail.fields + 1] = {
          type = "string",
          key = q.id,
          title = q.header or "Question",
          description = q.question,
          options = options,
          custom = q.isOther,
        }
      end
    elseif method == "item/commandExecution/requestApproval" then
      if
        type(p.command) ~= "string"
        or p.additionalPermissions and p.additionalPermissions ~= vim.NIL
      then
        state.client.respond(message.id, { decision = "decline" })
        return
      end
      kind = "permission"
      detail = {
        action = "Run command",
        resources = { p.command },
        message = p.reason ~= vim.NIL and p.reason or nil,
      }
    elseif method == "item/fileChange/requestApproval" then
      if not state.file_changes[p.itemId] or p.grantRoot and p.grantRoot ~= vim.NIL then
        state.client.respond(message.id, { decision = "decline" })
        return
      end
      kind = "permission"
      detail = {
        action = "Edit files",
        resources = state.file_changes[p.itemId],
        message = p.reason ~= vim.NIL and p.reason or nil,
      }
    elseif method == "item/permissions/requestApproval" then
      state.client.respond(message.id, { permissions = vim.empty_dict(), scope = "turn" })
      return
    else
      state.client.respond(message.id, nil, { code = -32601, message = "Unsupported request" })
      return
    end
    state.sequence = state.sequence + 1
    state.pending[#state.pending + 1] = {
      id = state.generation .. ":" .. state.sequence,
      rpc_id = message.id,
      kind = kind,
      detail = detail,
    }
  elseif method == "serverRequest/resolved" then
    for i, pending in ipairs(state.pending) do
      if pending.rpc_id == p.requestId then
        table.remove(state.pending, i)
        break
      end
    end
  elseif method == "item/agentMessage/delta" then
    set_message(state, p.itemId, p.delta, true)
    emit(state, { kind = "delta", message_id = p.itemId, text = p.delta })
    return
  elseif method == "item/started" and p.item.type == "fileChange" then
    local files = {}
    for _, change in ipairs(p.item.changes or {}) do
      files[#files + 1] = change.path
    end
    state.file_changes[p.item.id] = files
    return
  elseif method == "item/completed" and p.item.type == "agentMessage" then
    set_message(state, p.item.id, p.item.text, false)
  elseif method == "turn/started" then
    state.status = "running"
  elseif method == "turn/completed" then
    state.status = p.turn.status == "completed" and "succeeded" or p.turn.status
    state.pending, state.file_changes = {}, {}
  else
    return
  end
  emit(state, { kind = "reconcile" })
end

function M.valid_id(id)
  return type(id) == "string"
    and #id == 36
    and id:match("^%x%x%x%x%x%x%x%x%-%x%x%x%x%-%x%x%x%x%-%x%x%x%x%-%x+$") ~= nil
end

local generation = 0

function M.new(transport)
  local sessions = transport and {} or live
  local adapter = {}
  local function connect(root, id, done)
    generation = generation + 1
    local state = {
      id = id,
      worktree = root,
      status = "idle",
      pending = {},
      text = "",
      listeners = {},
      generation = generation,
      sequence = 0,
      file_changes = {},
    }
    local ok, client = pcall(transport or function(cwd, on_message, on_exit)
      return require("user.agent_note.jsonl").start(
        { "codex", "app-server" },
        cwd,
        on_message,
        on_exit
      )
    end, root, function(message)
      receive(state, message)
    end, function()
      state.dead = true
      state.status = "interrupted"
      state.pending = {}
      emit(state, { kind = "reconcile" })
    end)
    if not ok then
      return done("Could not start Codex App Server")
    end
    state.client = client
    client.request("initialize", {
      clientInfo = { name = "neovim_agent_note", version = "0.1.0" },
      capabilities = { experimentalApi = true },
    }, function(err)
      if err then
        client.close()
        return done(err)
      end
      client.notify("initialized")
      client.request(
        id and "thread/resume" or "thread/start",
        id and { threadId = id } or { cwd = root },
        function(thread_error, result)
          local thread = result and result.thread
          if
            thread_error
            or not thread
            or not M.valid_id(thread.id)
            or (id and thread.id ~= id)
            or vim.uv.fs_realpath(thread.cwd or "") ~= root
          then
            client.close()
            return done(thread_error or "Codex thread does not match the bound worktree")
          end
          state.id = thread.id
          for _, turn in ipairs(thread.turns or {}) do
            state.status = turn.status == "completed" and "succeeded" or turn.status
            for _, item in ipairs(turn.items or {}) do
              if item.type == "agentMessage" then
                set_message(state, item.id, item.text, false)
              end
            end
          end
          if state.status == "inProgress" or state.status == "running" then
            state.status = "interrupted"
          end
          sessions[state.id] = state
          done(nil, state)
        end
      )
    end)
  end

  function adapter.create(worktree, done)
    connect(worktree, nil, function(err, state)
      return done(err, state and { session_id = state.id, worktree = worktree })
    end)
  end

  function adapter.snapshot(binding, done)
    local state = sessions[binding.session_id]
    if state and state.worktree ~= binding.worktree then
      return done("Codex thread does not match the bound worktree")
    end
    if not state or state.dead then
      local previous = state
      if previous and previous.reconnecting then
        previous.reconnecting[#previous.reconnecting + 1] = done
        return
      end
      previous = previous or { worktree = binding.worktree, dead = true, listeners = {} }
      sessions[binding.session_id] = previous
      previous.reconnecting = { done }
      return connect(binding.worktree, binding.session_id, function(err, connected)
        if connected then
          connected.listeners = previous.listeners
        end
        local waiting = previous.reconnecting
        previous.reconnecting = nil
        for _, cb in ipairs(waiting) do
          cb(err, connected and snapshot(connected))
        end
      end)
    end
    done(nil, snapshot(state))
  end

  function adapter.send(binding, text, done)
    local state = sessions[binding.session_id]
    if
      not state
      or state.dead
      or state.worktree ~= binding.worktree
      or state.status == "running"
    then
      return done("Codex thread is unavailable or already running")
    end
    state.status = "running"
    state.client.request(
      "turn/start",
      { threadId = state.id, input = { { type = "text", text = text } } },
      function(err, result)
        if err then
          state.status = "interrupted"
        end
        done(err, result)
      end
    )
  end

  function adapter.watch(binding, on_change)
    local state = sessions[binding.session_id]
    if not state then
      state = { worktree = binding.worktree, dead = true, listeners = {} }
      sessions[binding.session_id] = state
    end
    local listeners = state.listeners
    listeners[on_change] = true
    return function()
      listeners[on_change] = nil
    end
  end

  function adapter.reply(binding, request, answer, done)
    local state = sessions[binding.session_id]
    if not state or state.dead or state.worktree ~= binding.worktree then
      return done("Codex request is no longer pending")
    end
    for i, pending in ipairs(state.pending) do
      if pending.id == request.id then
        local result
        if pending.kind == "permission" and (answer == "once" or answer == "reject") then
          result = { decision = answer == "once" and "accept" or "decline" }
        elseif pending.kind == "question" and type(answer) == "table" then
          local answers = vim.empty_dict()
          for key, value in pairs(answer) do
            answers[key] = { answers = { value } }
          end
          result = { answers = answers }
        else
          return done("Unsupported Codex request answer")
        end
        if state.client.respond(pending.rpc_id, result) == false then
          return done("Could not deliver Codex request answer")
        end
        table.remove(state.pending, i)
        return done(nil)
      end
    end
    done("Codex request is no longer pending")
  end

  return adapter
end

return M

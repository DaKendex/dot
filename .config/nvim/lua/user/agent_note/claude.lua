local M = {}
local live = {}

function M.check()
  local bridge = vim.api.nvim_get_runtime_file("agent-note-claude/bridge.mjs", false)[1]
  bridge = bridge and vim.uv.fs_realpath(bridge)
  local path = bridge
    and vim.fs.dirname(bridge) .. "/node_modules/@anthropic-ai/claude-agent-sdk/package.json"
  if not path or not vim.uv.fs_stat(path) then
    return nil,
      "Install the optional Claude AgentNote helper with npm ci in .config/nvim/agent-note-claude"
  end
  return bridge
end

function M.valid_id(id)
  return type(id) == "string"
    and #id == 36
    and id:match("^%x%x%x%x%x%x%x%x%-%x%x%x%x%-%x%x%x%x%-%x%x%x%x%-%x+$") ~= nil
end

local function start(root, on_message, on_exit)
  local bridge = assert(M.check())
  local state_dir = vim.fn.stdpath("state") .. "/agent-note/claude"
  return require("user.agent_note.jsonl").start(
    { "node", bridge, state_dir },
    root,
    on_message,
    on_exit
  )
end

function M.new(transport)
  local sessions = transport and {} or live
  transport = transport or start
  local adapter = {}

  local function emit(state, event)
    for listener in pairs(state.listeners) do
      listener(event)
    end
  end

  local function connect(state, id, done)
    local ok, client = pcall(transport, state.worktree, function(msg)
      if msg.method == "delta" then
        emit(state, { kind = "delta", message_id = msg.params.message_id, text = msg.params.text })
      elseif msg.method == "changed" then
        emit(state, { kind = "reconcile" })
      end
    end, function()
      state.client = nil
      if next(state.listeners) then
        for _, watcher in pairs(state.listeners) do
          watcher("Claude helper disconnected. Reopen the note to reconnect.")
        end
      end
    end)
    if not ok then
      return done("Could not start Claude AgentNote helper")
    end
    client.request(
      id and "resume" or "create",
      id and { sessionId = id } or nil,
      function(err, binding)
        if
          err
          or not binding
          or binding.worktree ~= state.worktree
          or not M.valid_id(binding.session_id)
          or id and binding.session_id ~= id
        then
          client.close()
          return done(err or "Claude session does not match the bound worktree")
        end
        state.client = client
        sessions[binding.session_id] = state
        done(nil, binding)
      end
    )
  end

  local function state_for(binding)
    local existing = sessions[binding.session_id]
    if existing and existing.worktree ~= binding.worktree then
      return nil
    end
    if not existing then
      existing = { worktree = binding.worktree, listeners = {} }
      sessions[binding.session_id] = existing
    end
    return existing
  end

  function adapter.create(worktree, done)
    connect({ worktree = worktree, listeners = {} }, nil, done)
  end

  function adapter.snapshot(binding, done)
    local state = state_for(binding)
    if not state then
      return done("Claude session does not match the bound worktree")
    end
    if state.client then
      return state.client.request("snapshot", nil, done)
    end
    if state.connecting then
      state.connecting[#state.connecting + 1] = done
      return
    end
    state.connecting = { done }
    connect(state, binding.session_id, function(err)
      local waiting = state.connecting
      state.connecting = nil
      for _, cb in ipairs(waiting) do
        if err then
          cb(err)
        else
          state.client.request("snapshot", nil, cb)
        end
      end
    end)
  end

  function adapter.send(binding, text, done)
    local state = state_for(binding)
    if not state or not state.client then
      return done("Claude helper is disconnected")
    end
    state.client.request("prompt", { text = text }, done)
  end

  function adapter.watch(binding, on_change, on_error)
    local state = state_for(binding)
    if not state then
      return function() end
    end
    state.listeners[on_change] = on_error or function() end
    return function()
      state.listeners[on_change] = nil
    end
  end

  function adapter.reply(binding, request, answer, done)
    local state = state_for(binding)
    if not state or not state.client then
      return done("Claude request is no longer pending")
    end
    state.client.request("reply", { requestId = request.id, answer = answer }, done)
  end

  return adapter
end

return M

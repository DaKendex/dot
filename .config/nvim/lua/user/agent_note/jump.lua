-- Goes to where an agent thread lives: this Neovim, the owner's tmux pane, or
-- a new window in the worktree's tmux session. Every command is an argv list.
local M = {}
local probe_timeout = 1500

local function warn(message)
  vim.notify(message, vim.log.levels.WARN, { title = "Agent note" })
end

function M.probe_path()
  return vim.api.nvim_get_runtime_file("agent-note-probe.lua", false)[1]
end

function M.tmux_socket()
  return vim.env.TMUX and vim.split(vim.env.TMUX, ",", { plain = true })[1] or nil
end

function M.sessions(socket)
  local result = vim
    .system(
      { "tmux", "-S", socket, "list-sessions", "-F", "#{session_id}\t#{session_path}" },
      { text = true }
    )
    :wait(2000)
  local sessions = {}
  if result.code == 0 then
    for line in vim.gsplit(result.stdout or "", "\n", { plain = true, trimempty = true }) do
      local id, path = line:match("^(%$%d+)\t(.*)$")
      if id then
        sessions[#sessions + 1] = { id = id, path = path }
      end
    end
  end
  return sessions
end

function M.window_argv(socket, session, worktree, note, key)
  local argv = { "tmux", "-S", socket, "new-window", "-t", session .. ":", "-c", worktree }
  vim.list_extend(argv, vim.g.agent_note_nvim or { vim.v.progpath })
  vim.list_extend(argv, { "+AgentNote resume " .. key, "--", note })
  return argv
end

function M.plan(item, env)
  if env.self_owns then
    return { { op = "show" } }
  end
  if item.observation == "live" then
    if env.in_tmux then
      return { { op = "probe", server = item.owner.nvim_server, key = item.key } }
    end
    return {
      {
        op = "notice",
        text = "Thread is open in another Neovim (tmux pane "
          .. tostring(item.owner.tmux_pane)
          .. ")",
      },
    }
  end
  if not env.in_tmux then
    return { { op = "open" }, { op = "notice", text = "Opened here; not inside tmux" } }
  end
  for _, session in ipairs(env.sessions or {}) do
    if session.path == item.worktree then
      return { { op = "window", session = session.id } }
    end
  end
  return { { op = "cmd", argv = { "sesh", "connect", item.worktree } }, { op = "window" } }
end

local function open_here(item)
  vim.cmd({ cmd = "drop", args = { item.note }, magic = { file = false } })
  local ok, err = require("user.agent_note").resume(vim.api.nvim_get_current_buf(), item.key)
  if not ok and err then
    warn(err)
  end
end

function M.execute(steps, item, ctx)
  local function run(index)
    local step = steps[index]
    if not step then
      return
    end
    local function next_step(code, stderr)
      vim.schedule(function()
        if code ~= 0 then
          return warn("Jump failed: " .. vim.trim(stderr or ""))
        end
        run(index + 1)
      end)
    end
    if step.op == "show" then
      require("user.agent_note.thread").show(item.key)
      run(index + 1)
    elseif step.op == "open" then
      open_here(item)
      run(index + 1)
    elseif step.op == "notice" then
      warn(step.text)
      run(index + 1)
    elseif step.op == "cmd" then
      vim.system(step.argv, { text = true }, function(r)
        next_step(r.code, r.stderr)
      end)
    elseif step.op == "probe" then
      local argv = {
        vim.v.progpath,
        "--headless",
        "--clean",
        "-l",
        M.probe_path(),
        step.server,
        step.key,
        "show",
      }
      vim.system(argv, { text = true, timeout = probe_timeout }, function(r)
        vim.schedule(function()
          local ok, answer = pcall(vim.json.decode, r.stdout or "")
          if r.code ~= 0 or not ok or type(answer) ~= "table" or type(answer.pane) ~= "string" then
            return warn("Thread owner is unreachable")
          end
          local socket = type(answer.socket) == "string" and answer.socket or ctx.tmux_socket
          vim.system(
            { "tmux", "-S", socket, "switch-client", "-t", answer.pane },
            { text = true },
            function(s)
              next_step(s.code, s.stderr)
            end
          )
        end)
      end)
    elseif step.op == "window" then
      local session = step.session
      if not session then
        for _, candidate in ipairs(M.sessions(ctx.tmux_socket)) do
          if candidate.path == item.worktree then
            session = candidate.id
          end
        end
      end
      if not session then
        return warn("No tmux session for " .. item.worktree)
      end
      local argv = M.window_argv(ctx.tmux_socket, session, item.worktree, item.note, item.key)
      vim.system(argv, { text = true }, function(r)
        vim.schedule(function()
          if r.code ~= 0 then
            return warn("Jump failed: " .. vim.trim(r.stderr or ""))
          end
          vim.system(
            { "tmux", "-S", ctx.tmux_socket, "switch-client", "-t", session },
            { text = true }
          )
          run(index + 1)
        end)
      end)
    end
  end
  run(1)
end

function M.run(key)
  local item
  for _, candidate in ipairs(require("user.agent_note.threads").list()) do
    if candidate.key == key then
      item = candidate
    end
  end
  if not item then
    return warn("Unknown agent thread")
  end
  local socket = M.tmux_socket()
  local env = {
    self_owns = require("user.agent_note.thread").owns(key),
    in_tmux = socket ~= nil,
    tmux_socket = socket,
    sessions = socket and M.sessions(socket) or {},
  }
  M.execute(M.plan(item, env), item, { tmux_socket = socket })
end

return M

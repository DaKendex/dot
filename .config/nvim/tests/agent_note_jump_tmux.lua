-- Live jump on an isolated tmux server: no live owner, no session yet, so the
-- jump runs sesh (stubbed) and opens a Neovim window in the new session.
local jump = require("user.agent_note.jump")
if vim.fn.executable("tmux") ~= 1 then
  print("Agent note tmux jump checks skipped: tmux is not installed")
  return
end
local root = assert(vim.env.AGENT_NOTE_TEST_ROOT)
local worktree = assert(vim.uv.fs_realpath(vim.env.AGENT_NOTE_TEST_WORKTREE))
local server = "agentnote-test-" .. vim.fn.getpid()
local function tmux(...)
  return vim.system({ "tmux", "-L", server, "-f", "/dev/null", ... }, { text = true }):wait(5000)
end
assert(tmux("new-session", "-d", "-s", "base", "-c", root).code == 0)
local ok, err = pcall(function()
  local socket = vim.trim(tmux("display-message", "-p", "#{socket_path}").stdout)
  local bin = root .. "/bin"
  vim.fn.mkdir(bin, "p")
  vim.fn.writefile({
    "#!/bin/sh",
    'printf "%s\\n" "$@" > "' .. root .. '/sesh.argv"',
    'exec tmux -S "' .. socket .. '" new-session -d -s work -c "$2"',
  }, bin .. "/sesh")
  vim.uv.fs_chmod(bin .. "/sesh", 493)
  vim.env.PATH = bin .. ":" .. vim.env.PATH
  vim.g.agent_note_nvim = { vim.v.progpath, "-u", "NONE", "-i", "NONE", "-n" }

  local note = root .. "/odd 'note' $x.md"
  vim.fn.writefile({ "## Task" }, note)
  local item =
    { key = string.rep("f", 32), note = note, worktree = worktree, observation = "closed" }
  local env = { in_tmux = true, tmux_socket = socket, sessions = jump.sessions(socket) }
  local steps = jump.plan(item, env)
  assert(steps[1].op == "cmd" and steps[1].argv[1] == "sesh", vim.inspect(steps))
  jump.execute(steps, item, { tmux_socket = socket })
  local found
  assert(
    vim.wait(8000, function()
      local r = tmux("list-panes", "-a", "-F", "#{session_path}\t#{pane_current_command}")
      for line in vim.gsplit(r.stdout or "", "\n", { trimempty = true }) do
        local path, command = line:match("^(.-)\t(.*)$")
        if path == worktree and command == "nvim" then
          found = true
        end
      end
      return found
    end, 100),
    "No Neovim window appeared in the worktree session"
  )
  assert(vim.deep_equal(vim.fn.readfile(root .. "/sesh.argv"), { "connect", worktree }))
end)
tmux("kill-server")
assert(ok, err)
print("Agent note tmux jump checks passed")

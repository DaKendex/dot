local jump = require("user.agent_note.jump")
local root = assert(vim.env.AGENT_NOTE_TEST_ROOT)
local key = string.rep("d", 32)
local note = "/tmp/a b/it's $x é.md"
local worktree = "/tmp/work tree"
local item = { key = key, note = note, worktree = worktree, observation = "closed", owner = nil }
vim.g.agent_note_nvim = { "nvim" }

assert(vim.deep_equal(jump.plan(item, { self_owns = true }), { { op = "show" } }))

local live = vim.tbl_extend("force", item, {
  observation = "live",
  owner = { nvim_server = "/tmp/nvim.sock", tmux_pane = "%7" },
})
assert(
  vim.deep_equal(
    jump.plan(live, { in_tmux = true, tmux_socket = "/tmp/tmux" }),
    { { op = "probe", server = "/tmp/nvim.sock", key = key } }
  )
)
local outside = jump.plan(live, { in_tmux = false })
assert(#outside == 1 and outside[1].op == "notice", vim.inspect(outside))

local env =
  { in_tmux = true, tmux_socket = "/tmp/tmux", sessions = { { id = "$4", path = worktree } } }
assert(vim.deep_equal(jump.plan(item, env), { { op = "window", session = "$4" } }))
env.sessions = { { id = "$1", path = "/elsewhere" } }
assert(
  vim.deep_equal(
    jump.plan(item, env),
    { { op = "cmd", argv = { "sesh", "connect", worktree } }, { op = "window" } }
  )
)
local here = jump.plan(item, { in_tmux = false })
assert(here[1].op == "open" and here[2].op == "notice", vim.inspect(here))

assert(vim.deep_equal(jump.window_argv("/tmp/tmux", "$4", worktree, note, key), {
  "tmux",
  "-S",
  "/tmp/tmux",
  "new-window",
  "-t",
  "$4:",
  "-c",
  worktree,
  "nvim",
  "+AgentNote resume " .. key,
  "--",
  note,
}))
for i, value in ipairs(jump.window_argv("/tmp/tmux", "$4", worktree, note, key)) do
  assert(i == 10 or not value:find(key, 1, true), "Only the resume argument may carry the key")
end

-- Probe a live owner over its RPC socket.
local function owner(mode)
  local sock = root .. "/owner-" .. mode .. ".sock"
  local env_vars =
    { AGENT_NOTE_MODE = mode, AGENT_NOTE_KEY = key, TMUX = "/tmp/fake-tmux,1,0", TMUX_PANE = "%99" }
  local proc = vim.system({
    "nvim",
    "--headless",
    "-u",
    "NONE",
    "-i",
    "NONE",
    "-n",
    "--listen",
    sock,
    "--cmd",
    "set rtp^=.config/nvim",
    "-c",
    "luafile .config/nvim/tests/fixtures/owner_child.lua",
  }, { env = env_vars })
  assert(
    vim.wait(5000, function()
      return vim.uv.fs_stat(sock) ~= nil
    end, 20),
    "Owner Neovim did not start"
  )
  vim.wait(300)
  return proc, sock
end

local proc, sock = owner("own")
local result = vim
  .system(
    { "nvim", "--headless", "--clean", "-l", jump.probe_path(), sock, key, "check" },
    { timeout = 3000 }
  )
  :wait()
assert(result.code == 0, "Probe failed: " .. tostring(result.stderr))
local answer = vim.json.decode(result.stdout)
assert(answer.pane == "%99" and answer.socket == "/tmp/fake-tmux", vim.inspect(answer))
local refused = vim
  .system(
    { "nvim", "--headless", "--clean", "-l", jump.probe_path(), sock, string.rep("e", 32), "check" },
    { timeout = 3000 }
  )
  :wait()
assert(refused.code ~= 0, "A Neovim that does not own the key must refuse")
proc:kill(15)
proc:wait()

-- A hung owner must time out without freezing this Neovim.
proc, sock = owner("hang")
local notices, ticks = {}, 0
vim.notify = function(msg)
  notices[#notices + 1] = msg
end
local timer = vim.uv.new_timer()
timer:start(50, 50, function()
  ticks = ticks + 1
end)
local started = vim.uv.hrtime()
jump.execute({ { op = "probe", server = sock, key = key } }, live, { tmux_socket = "/tmp/tmux" })
assert(
  vim.wait(4000, function()
    return #notices > 0
  end, 20),
  "No unreachable notice"
)
local elapsed = (vim.uv.hrtime() - started) / 1e6
timer:stop()
timer:close()
assert(notices[1]:match("unreachable"), notices[1])
assert(elapsed < 2500, "Probe timeout took " .. elapsed .. " ms")
assert(ticks >= 10, "This Neovim froze during the probe")
proc:kill(9)
proc:wait()
print("Agent note jump checks passed")

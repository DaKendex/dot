local views = require("user.agent_note.views")
local files = require("user.agent_note.files")
local storage = require("user.agent_note.binding")
local uv = vim.uv
local worktree = assert(uv.fs_realpath(vim.env.AGENT_NOTE_TEST_WORKTREE))
local name = vim.fs.basename(worktree)
local now = os.time()

assert(vim.deep_equal(views.lines({}), { { text = "No agent threads" } }))
local lines = views.lines({
  {
    key = "k1",
    backend = "codex",
    worktree = worktree,
    heading = "Fix",
    turn = "waiting",
    observation = "live",
    updated = now - 5,
  },
  {
    key = "k2",
    backend = "claude",
    worktree = worktree,
    heading = "Docs",
    turn = "succeeded",
    observation = "closed",
    updated = now - 300,
    missing = true,
  },
  {
    key = "k3",
    backend = "opencode",
    worktree = worktree,
    heading = "Plan",
    turn = "idle",
    observation = "unreachable",
    updated = now - 3 * 3600,
  },
  {
    key = "k4",
    backend = "opencode",
    worktree = worktree,
    heading = "Old",
    turn = "failed",
    observation = "closed",
    updated = now - 2 * 86400,
  },
})
assert(
  vim.deep_equal(lines, {
    { key = "k1", text = "Codex  " .. name .. "  Fix  waiting  now" },
    { key = "k2", text = "Claude Code  " .. name .. "  Docs  succeeded  closed  missing  5m" },
    { key = "k3", text = "OpenCode  " .. name .. "  Plan  idle  unreachable  3h" },
    { key = "k4", text = "OpenCode  " .. name .. "  Old  failed  closed  2d" },
  }),
  vim.inspect(lines)
)

-- Forget refuses a live thread and deletes a closed one only after confirmation.
local notices = {}
vim.notify = function(msg)
  notices[#notices + 1] = msg
end
local function fixture()
  local key = storage.new_key()
  assert(storage.write(key, { backend = "codex", session_id = "x", worktree = worktree }))
  local status = files.dir("status") .. "/" .. key .. ".json"
  assert(files.atomic_write(status, "{}"))
  return key, status, files.root() .. "/" .. key .. ".json"
end
local key, status, binding = fixture()
views.forget({ key = key, observation = "live" })
assert(uv.fs_stat(status) and uv.fs_stat(binding), "A live thread must not be forgotten")
assert(notices[#notices]:match("live Neovim"))
vim.ui.select = function(_, _, cb)
  cb("Cancel")
end
views.forget({ key = key, observation = "closed" })
assert(uv.fs_stat(status), "Cancel must keep the thread")
vim.ui.select = function(_, _, cb)
  cb("Forget")
end
views.forget({ key = key, observation = "closed" })
assert(not uv.fs_stat(status) and not uv.fs_stat(binding), "Forget must delete both files")
assert(
  not uv.fs_stat(files.dir("owners") .. "/" .. key .. ".lock"),
  "Forget must release its claim"
)

-- watch refreshes on status changes and closes every handle on stop.
local function handles()
  local n = 0
  uv.walk(function(h)
    if not h:is_closing() then
      n = n + 1
    end
  end)
  return n
end
local baseline = handles()
local refreshed = 0
local stop = views.watch(function()
  refreshed = refreshed + 1
end)
assert(files.atomic_write(files.dir("status") .. "/" .. string.rep("9", 32) .. ".json", "{}"))
assert(
  vim.wait(2000, function()
    return refreshed > 0
  end, 20),
  "A status write must refresh the view"
)
stop()
vim.wait(50)
assert(handles() == baseline, "watch must close its handles: " .. handles() .. " vs " .. baseline)

-- Dashboard smoke test with the pinned snacks plugin, when installed.
local snacks = vim.fn.expand("~/.local/share/nvim/lazy/snacks.nvim")
if vim.fn.isdirectory(snacks) == 1 then
  vim.opt.rtp:prepend(snacks)
  require("snacks").setup({})
  Snacks.dashboard.open({ sections = { views.section } })
  local text = table.concat(vim.api.nvim_buf_get_lines(0, 0, -1, false), "\n")
  assert(text:find("Agent threads", 1, true), "Dashboard did not render the section")
else
  print("Dashboard smoke check skipped: snacks.nvim is not installed")
end
print("Agent note view checks passed")

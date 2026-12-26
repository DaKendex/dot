local threads = require("user.agent_note.threads")
local files = require("user.agent_note.files")
local owner = require("user.agent_note.owner")
local root = assert(vim.env.AGENT_NOTE_TEST_ROOT)
local worktree = assert(vim.uv.fs_realpath(vim.env.AGENT_NOTE_TEST_WORKTREE))

local items, warnings = threads.list()
assert(#items == 0 and #warnings == 0, "No status directory must mean an empty list")
assert(vim.fn.isdirectory(files.root() .. "/status") == 0, "Reading must not create the directory")

local note = root .. "/note.md"
vim.fn.writefile({ "## Task" }, note)
local live = vim.deepcopy(owner.self())
local function put(id, turn, updated, with_owner, overrides)
  local key = string.rep(id, 32)
  local record = vim.tbl_extend("force", {
    backend = "codex",
    worktree = worktree,
    note = note,
    heading = "H" .. id,
    turn = turn,
    updated = updated,
    version = 1,
    owner = with_owner and live or nil,
  }, overrides or {})
  assert(files.atomic_write(files.dir("status") .. "/" .. key .. ".json", vim.json.encode(record)))
  return key
end
put("1", "succeeded", 500, true)
put("2", "waiting", 100, true)
put("3", "running", 200, true)
put("4", "waiting", 900, false)
put("5", "idle", 300, false, { note = root .. "/gone.md" })
put("6", "failed", 500, false)
put("7", "waiting", 50, true, { owner = { pid = live.pid, started = "Mon Jan  1 00:00:00 2001" } })
vim.fn.writefile({ "{not json" }, files.dir("status") .. "/" .. string.rep("8", 32) .. ".json")
vim.fn.writefile({ "{}" }, files.dir("status") .. "/.tmp-abc")

items, warnings = threads.list()
local order = vim.tbl_map(function(item)
  return item.heading
end, items)
assert(
  vim.deep_equal(order, { "H2", "H3", "H4", "H1", "H6", "H5", "H7" }),
  "Unexpected order: " .. vim.inspect(order)
)
assert(#warnings == 1 and warnings[1]:match(string.rep("8", 32)), vim.inspect(warnings))
assert(items[1].observation == "live" and items[1].key == string.rep("2", 32))
assert(items[3].observation == "closed", "A closed waiting thread is not live")
assert(items[7].observation == "closed", "A reused PID is not a live owner")
assert(items[6].missing and not items[1].missing, "A missing note must be flagged")
print("Agent note thread list checks passed")

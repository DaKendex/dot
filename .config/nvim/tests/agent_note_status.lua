local files = require("user.agent_note.files")
local status = require("user.agent_note.status")
local key = string.rep("b", 32)
local path = files.dir("status") .. "/" .. key .. ".json"
local writes = 0
local real = files.atomic_write
files.atomic_write = function(p, text)
  if p == path then
    writes = writes + 1
  end
  return real(p, text)
end
local function settle()
  vim.wait(300)
end

assert(status.turn({ status = "running", requests = { {} } }) == "waiting")
assert(status.turn({ status = "succeeded", requests = {} }) == "succeeded")
assert(status.turn({ status = "interrupted", requests = {} }) == "interrupted")
assert(status.turn({ status = "weird", requests = {} }) == "idle")
assert(status.turn(nil, "disconnected") == nil, "An error must not invent a turn")

local w =
  status.writer(key, { backend = "codex", worktree = "/w", note = "/n.md", heading = "Task" })
w.update({ turn = "running", requests = 0 })
w.update({ turn = "running", requests = 0 })
settle()
assert(writes == 1, "Repeated updates must coalesce, got " .. writes)
w.update({ turn = "running", requests = 0 })
settle()
assert(writes == 1, "An unchanged record must not be rewritten")
local record = files.read_json(path)
assert(record.turn == "running" and record.backend == "codex" and record.heading == "Task")
assert(record.owner.pid == vim.fn.getpid() and record.version >= 1 and record.updated > 0)
assert(vim.uv.fs_stat(path).mode % 512 == 384)

w.update({ heading = "Renamed" })
settle()
assert(writes == 2 and files.read_json(path).heading == "Renamed", "A heading change must persist")

w.update({ preview = string.rep("x", 500) })
settle()
assert(#files.read_json(path).preview == 200)
vim.g.agent_note_preview = false
w.update({ preview = "secret reply" })
settle()
assert(files.read_json(path).preview == nil, "Disabled previews must not be stored")
vim.g.agent_note_preview = nil

w.update({ turn = "waiting", requests = 1 })
w.close()
record = files.read_json(path)
assert(record.owner == nil and record.turn == "waiting", "close must flush without owner")
print("Agent note status checks passed")

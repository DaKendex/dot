local ui = require("user.agent_note")
local thread = require("user.agent_note.thread")
local storage = require("user.agent_note.binding")
local files = require("user.agent_note.files")
local root = assert(vim.env.AGENT_NOTE_TEST_ROOT)
local worktree = assert(vim.uv.fs_realpath(vim.env.AGENT_NOTE_TEST_WORKTREE))
vim.o.hidden = true
local notices = {}
vim.notify = function(msg)
  notices[#notices + 1] = msg
end
vim.ui.select = function(_, _, cb)
  cb(nil)
end

local pending, creations, mode = {}, 0, "idle"
local fake = {
  create = function(_, done)
    creations = creations + 1
    done(nil, { session_id = "ses_fixture", worktree = worktree })
  end,
  snapshot = function(_, done)
    pending[#pending + 1] = done
  end,
  watch = function()
    return function() end
  end,
  send = function() end,
  reply = function() end,
}
local function flush()
  while #pending > 0 do
    table.remove(pending, 1)(nil, {
      status = mode,
      reply_text = "Reply",
      requests = mode == "waiting" and { { id = "r" } } or {},
    })
  end
end

-- Stale snapshots must not overwrite newer ones.
local key = storage.new_key()
assert(
  storage.write(key, { backend = "opencode", session_id = "ses_fixture", worktree = worktree })
)
local t = assert(
  thread.ensure(
    key,
    storage.read(key),
    fake,
    { backend = "opencode", worktree = worktree, heading = "T" }
  )
)
pending = {}
t.refresh()
t.refresh()
local first, second = pending[1], pending[2]
pending = {}
second(nil, { status = "succeeded", reply_text = "new", requests = {} })
first(nil, { status = "running", reply_text = "old", requests = {} })
assert(t.snapshot.status == "succeeded", "A stale snapshot overwrote a newer one")
assert(thread.ensure(key, storage.read(key), fake, {}) == t, "ensure must reuse the thread")
assert(thread.owns(key))

-- resume refuses a mismatched marker and never creates.
local note = root .. "/resume.md"
vim.fn.writefile({ "## Task", "<!-- agent-note: " .. key .. " -->", "@agent: hi" }, note)
vim.cmd.edit(vim.fn.fnameescape(note))
vim.bo.filetype = "markdown"
local buf = vim.api.nvim_get_current_buf()
local ok, err = ui.resume(buf, string.rep("c", 32))
assert(not ok and err, "resume must refuse a different key")
ok, err = ui.resume(buf, key)
flush()
assert(ok, err)
assert(creations == 0, "resume must never create a session")

-- A copy of the note that shares its marker is refused.
local copy = root .. "/copy.md"
vim.fn.writefile(vim.fn.readfile(note), copy)
vim.cmd.edit(vim.fn.fnameescape(copy))
vim.bo.filetype = "markdown"
ok, err = ui.resume(vim.api.nvim_get_current_buf(), key)
assert(not ok and err:match("copy"), "A copied marker must be refused: " .. tostring(err))

-- Unloading the note while a request is pending keeps the thread live.
mode = "waiting"
vim.cmd.edit(vim.fn.fnameescape(note))
t.refresh()
flush()
vim.api.nvim_buf_delete(buf, { force = true })
vim.wait(400)
local record = files.read_json(files.dir("status") .. "/" .. key .. ".json")
assert(record and record.turn == "waiting" and record.owner, vim.inspect(record))
assert(record.heading == "Task", "The status must carry the heading text")
thread.close_all()
assert(files.read_json(files.dir("status") .. "/" .. key .. ".json").owner == nil)
assert(not thread.owns(key))
print("Agent note thread checks passed")

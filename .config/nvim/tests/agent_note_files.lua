local files = require("user.agent_note.files")
local storage = require("user.agent_note.binding")
local uv = vim.uv
local root = assert(vim.env.AGENT_NOTE_TEST_ROOT)
local worktree = assert(vim.uv.fs_realpath(vim.env.AGENT_NOTE_TEST_WORKTREE))

local function mode(path)
  return assert(uv.fs_stat(path)).mode % 512
end

local path = files.dir("status") .. "/x.json"
assert(files.atomic_write(path, '{"a":1}'))
assert(mode(path) == 384, "State files must be 0600")
assert(mode(files.root()) == 448, "State root must be 0700")
assert(mode(files.dir("status")) == 448, "State subdirectories must be 0700")
assert(files.read_json(path).a == 1)
assert(not files.read_json(files.root() .. "/absent.json"))

local a, b = storage.new_key(), storage.new_key()
assert(#a == 32 and a:match("^%x+$") and a ~= b, "Keys must be 32 random hex characters")
assert(storage.write(a, { session_id = "ses_fixture", worktree = worktree }))
assert(storage.read(a).session_id == "ses_fixture")
assert(mode(files.root() .. "/" .. a .. ".json") == 384)

local note = root .. "/note.md"
vim.fn.writefile({ "## Task", "<!-- agent-note: " .. a .. " -->" }, note)
note = uv.fs_realpath(note)
assert(storage.relocate(a, note) == "moved", "A binding without note must record it")
assert(storage.read(a).note == note)
assert(storage.relocate(a, note) == "same")
local copy = root .. "/copy.md"
vim.fn.writefile({ "## Task", "<!-- agent-note: " .. a .. " -->" }, copy)
copy = uv.fs_realpath(copy)
assert(storage.relocate(a, copy) == "copy", "A second file holding the marker is a copy")
assert(storage.read(a).note == note, "A copy must not change the recorded note")
uv.fs_unlink(note)
assert(storage.relocate(a, copy) == "moved", "The marker's file moved")
assert(storage.read(a).note == copy)
print("Agent note state file checks passed")

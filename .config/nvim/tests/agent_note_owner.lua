local owner = require("user.agent_note.owner")
local files = require("user.agent_note.files")
local uv = vim.uv
local key = string.rep("a", 32)
local lock = files.dir("owners") .. "/" .. key .. ".lock"

local function lstart(pid)
  return vim.trim(vim.system({ "ps", "-o", "lstart=", "-p", tostring(pid) }):wait().stdout)
end

local me = owner.self()
assert(me.pid == vim.fn.getpid() and me.started == lstart(me.pid) and me.started ~= "")
assert(owner.alive(me))
assert(owner.claim(key), "First claim must succeed")
assert(uv.fs_stat(lock).mode % 512 == 384, "Ownership claims must be 0600")
assert(owner.claim(key), "Reclaiming our own key must succeed")
assert(owner.get(key).pid == me.pid)

local dead = vim.system({ "true" })
local dead_pid = dead.pid
dead:wait()
assert(files.atomic_write(lock, vim.json.encode({ pid = dead_pid, started = "x" })))
assert(not owner.alive(owner.get(key)))
assert(owner.claim(key), "A dead owner's claim must be replaced")
assert(owner.get(key).pid == me.pid)

assert(
  files.atomic_write(lock, vim.json.encode({ pid = me.pid, started = "Mon Jan  1 00:00:00 2001" }))
)
assert(owner.claim(key), "A reused PID with another start time is stale")

local sleeper = vim.system({ "sleep", "30" })
local other = { pid = sleeper.pid, started = lstart(sleeper.pid), nvim_server = "/tmp/other" }
assert(files.atomic_write(lock, vim.json.encode(other)))
local ok, current = owner.claim(key)
assert(not ok and current.pid == sleeper.pid, "A live owner must refuse the claim")
owner.release(key)
assert(uv.fs_stat(lock), "Release must not remove another owner's claim")
sleeper:kill(9)
sleeper:wait()
assert(owner.claim(key))
owner.release(key)
assert(not uv.fs_stat(lock), "Release must remove our own claim")

local fd = assert(uv.fs_open(lock, "wx", 384))
uv.fs_close(fd)
local held, why = owner.claim(key)
assert(not held and type(why) == "string", "A claim still being written must not be removed")
assert(uv.fs_stat(lock))
uv.fs_unlink(lock)
print("Agent note ownership checks passed")

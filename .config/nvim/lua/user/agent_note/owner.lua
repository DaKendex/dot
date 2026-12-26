-- One Neovim owns a thread at a time. A claim is a lock file created with an
-- exclusive open; it names its process by PID plus start time so a crashed
-- owner, or an unrelated process that reused its PID, can be detected.
local files = require("user.agent_note.files")
local M = {}
local uv = vim.uv
local me

local function lstart(pid)
  local result = vim
    .system({ "ps", "-o", "lstart=", "-p", tostring(pid) }, { text = true })
    :wait(1000)
  return result.code == 0 and vim.trim(result.stdout or "") or nil
end

local function lock_path(key)
  return files.dir("owners") .. "/" .. key .. ".lock"
end

function M.self()
  if not me then
    local pid = vim.fn.getpid()
    me = { pid = pid, started = lstart(pid) or "", nvim_server = vim.v.servername }
  end
  return me
end

function M.alive(o)
  if type(o) ~= "table" or type(o.pid) ~= "number" or type(o.started) ~= "string" then
    return false
  end
  if o.pid == M.self().pid then
    return o.started == M.self().started
  end
  return uv.kill(o.pid, 0) == 0 and lstart(o.pid) == o.started
end

function M.get(key)
  return files.read_json(lock_path(key))
end

local function mine(o)
  return o and o.pid == M.self().pid and o.started == M.self().started
end

function M.claim(key)
  local path = lock_path(key)
  for _ = 1, 2 do
    local fd = uv.fs_open(path, "wx", 384)
    if fd then
      local text = vim.json.encode(M.self())
      local count = uv.fs_write(fd, text, 0)
      uv.fs_close(fd)
      if count ~= #text then
        uv.fs_unlink(path)
        return nil, "Could not write the ownership claim"
      end
      return true
    end
    local current = M.get(key)
    if mine(current) then
      return true
    end
    if current and M.alive(current) then
      return nil, current
    end
    local stat = not current and uv.fs_stat(path)
    if stat and os.time() - stat.mtime.sec < 2 then
      -- Another Neovim created the claim but has not written it yet.
      return nil, "The agent thread is being opened by another Neovim"
    end
    -- Stale or unreadable claim: remove it and try once more.
    uv.fs_unlink(path)
  end
  return nil, "Could not claim the agent thread"
end

function M.release(key)
  if mine(M.get(key)) then
    uv.fs_unlink(lock_path(key))
  end
end

return M

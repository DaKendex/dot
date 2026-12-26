-- Writes one status file per owned thread so every Neovim can list it.
local files = require("user.agent_note.files")
local owner = require("user.agent_note.owner")
local M = {}
local turns = { running = true, succeeded = true, failed = true, interrupted = true, idle = true }
local preview_limit = 200

function M.turn(snapshot, err)
  if err or type(snapshot) ~= "table" then
    return nil
  end
  if type(snapshot.requests) == "table" and #snapshot.requests > 0 then
    return "waiting"
  end
  if snapshot.status == "waiting" or turns[snapshot.status] then
    return snapshot.status
  end
  return "idle"
end

local function owner_record()
  local o = vim.deepcopy(owner.self())
  o.tmux_socket = vim.env.TMUX and vim.split(vim.env.TMUX, ",", { plain = true })[1] or nil
  o.tmux_pane = vim.env.TMUX_PANE
  return o
end

function M.writer(key, base)
  local path = files.dir("status") .. "/" .. key .. ".json"
  local record = vim.tbl_extend("force", {}, base, { version = 0 })
  local written, scheduled, closed

  local function comparable()
    local copy = vim.deepcopy(record)
    copy.updated, copy.version = nil, nil
    return copy
  end

  local function flush()
    scheduled = false
    local current = comparable()
    if written and vim.deep_equal(current, written) then
      return
    end
    record.version = record.version + 1
    record.updated = os.time()
    if files.atomic_write(path, vim.json.encode(record)) then
      written = current
    end
  end

  local function schedule()
    if closed or scheduled then
      return
    end
    scheduled = true
    vim.defer_fn(function()
      if not closed then
        flush()
      end
    end, 200)
  end

  local w = {}

  function w.update(fields)
    for name, value in pairs(fields) do
      if name == "preview" then
        value = vim.g.agent_note_preview ~= false
            and type(value) == "string"
            and value:sub(1, preview_limit)
          or nil
        record.preview = value
      else
        record[name] = value
      end
    end
    if vim.g.agent_note_preview == false then
      record.preview = nil
    end
    record.owner = owner_record()
    schedule()
  end

  function w.close()
    if closed then
      return
    end
    record.owner = nil
    flush()
    closed = true
  end

  return w
end

return M

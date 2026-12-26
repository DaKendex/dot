-- Lists agent threads from every Neovim by reading their status files.
local files = require("user.agent_note.files")
local owner = require("user.agent_note.owner")
local M = {}
local uv = vim.uv

local function rank(item)
  if item.observation ~= "live" then
    return 2
  end
  return item.turn == "waiting" and 0 or item.turn == "running" and 1 or 2
end

function M.list()
  local dir = vim.fn.stdpath("state") .. "/agent-note/status"
  local items, warnings = {}, {}
  if vim.fn.isdirectory(dir) ~= 1 then
    return items, warnings
  end
  for name, kind in vim.fs.dir(dir) do
    local key = name:match("^(%x+)%.json$")
    if kind == "file" and key and #key == 32 then
      local record = files.read_json(dir .. "/" .. name)
      if record then
        record.key = key
        record.observation = owner.alive(record.owner) and "live" or "closed"
        record.missing = not (
          type(record.note) == "string"
          and uv.fs_stat(record.note)
          and type(record.worktree) == "string"
          and vim.fn.isdirectory(record.worktree) == 1
        )
        record.updated = tonumber(record.updated) or 0
        items[#items + 1] = record
      else
        warnings[#warnings + 1] = name
      end
    end
  end
  table.sort(items, function(a, b)
    local ra, rb = rank(a), rank(b)
    if ra ~= rb then
      return ra < rb
    end
    if a.updated ~= b.updated then
      return a.updated > b.updated
    end
    return a.key < b.key
  end)
  return items, warnings
end

return M

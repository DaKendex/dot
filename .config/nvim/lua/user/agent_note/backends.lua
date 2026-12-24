local M = {}

local entries = {
  {
    id = "codex",
    label = "Codex",
    executable = "codex",
    valid_id = function(id)
      return require("user.agent_note.codex").valid_id(id)
    end,
    new = function()
      return require("user.agent_note.codex").new()
    end,
  },
  {
    id = "opencode",
    label = "OpenCode",
    executable = "opencode",
    valid_id = function(id)
      return type(id) == "string" and id:match("^ses[%w_-]+$") ~= nil
    end,
    new = function()
      return require("user.agent_note.opencode").new()
    end,
  },
}

function M.get(id)
  for _, entry in ipairs(entries) do
    if entry.id == id then
      return entry
    end
  end
end

function M.available()
  return vim.tbl_filter(function(entry)
    return vim.fn.executable(entry.executable) == 1
  end, entries)
end

function M.open(entry)
  if vim.fn.executable(entry.executable) ~= 1 then
    return nil, entry.label .. " requires `" .. entry.executable .. "` on PATH"
  end
  return entry.new()
end

return M

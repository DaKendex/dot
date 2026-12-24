local M = {}
local uv = vim.uv
local backends = require("user.agent_note.backends")

local function state_dir()
  return vim.fn.stdpath("state") .. "/agent-note"
end

function M.note_path(buf)
  local name = vim.api.nvim_buf_get_name(buf)
  local path = name ~= "" and uv.fs_realpath(name)
  local stat = path and uv.fs_stat(path)
  if
    not stat
    or stat.type ~= "file"
    or vim.bo[buf].buftype ~= ""
    or vim.bo[buf].filetype ~= "markdown"
  then
    return nil, "Open a saved scratch Markdown note first"
  end
  local roots = vim.list_extend({ "~/repo/obsidian" }, vim.g.agent_note_vault_roots or {})
  for _, root in ipairs(roots) do
    local real = uv.fs_realpath(vim.fn.expand(root))
    if real and (path == real or vim.startswith(path, real .. "/")) then
      return nil, "Use an agent note outside the synced vault"
    end
  end
  local dir = vim.fs.dirname(path)
  if vim.fs.find(".obsidian", { path = dir, upward = true })[1] then
    return nil, "Use an agent note outside the synced vault"
  end
  return path
end

function M.worktree(path)
  local root = path and uv.fs_realpath(vim.fn.expand(path))
  if not root or vim.fn.isdirectory(root) ~= 1 then
    return nil, "The selected Git worktree is unavailable"
  end
  local result = vim
    .system({ "git", "-C", root, "rev-parse", "--show-toplevel" }, { text = true })
    :wait(3000)
  if result.code ~= 0 or uv.fs_realpath(vim.trim(result.stdout or "")) ~= root then
    return nil, "Select the root directory of a Git worktree"
  end
  return root
end

function M.read(key)
  if #key ~= 32 or not key:match("^%x+$") then
    return nil, "Invalid task marker"
  end
  local ok, binding = pcall(function()
    return vim.json.decode(
      table.concat(vim.fn.readfile(state_dir() .. "/" .. key .. ".json"), "\n")
    )
  end)
  if not ok or type(binding) ~= "table" or type(binding.worktree) ~= "string" then
    return nil, "Missing or invalid local binding for this task"
  end
  if binding.backend == nil then
    binding.backend = "opencode"
  end
  local backend = backends.get(binding.backend)
  if not backend then
    return nil, "Unknown backend in the local agent binding"
  end
  if not backend.valid_id(binding.session_id) then
    return nil, "Invalid " .. backend.label .. " session ID in the local agent binding"
  end
  return binding
end

function M.write(binding)
  local bytes, err = uv.random(16)
  if not bytes then
    return nil, err
  end
  local key = (bytes:gsub(".", function(byte)
    return string.format("%02x", byte:byte())
  end))
  local dir = state_dir()
  vim.fn.mkdir(dir, "p", 448)
  local fd, path = uv.fs_mkstemp(dir .. "/binding-XXXXXX")
  if not fd then
    return nil, path
  end
  local text = vim.json.encode(binding)
  local count, write_error = uv.fs_write(fd, text, 0)
  local closed, close_error = uv.fs_close(fd)
  if count ~= #text or not closed then
    uv.fs_unlink(path)
    return nil, write_error or close_error or "Incomplete binding write"
  end
  local renamed, rename_error = uv.fs_rename(path, dir .. "/" .. key .. ".json")
  if not renamed then
    uv.fs_unlink(path)
    return nil, rename_error
  end
  return key
end

return M

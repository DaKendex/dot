local M = {}
local uv = vim.uv
local backends = require("user.agent_note.backends")
local files = require("user.agent_note.files")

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
  if not M.valid_key(key) then
    return nil, "Invalid task marker"
  end
  local binding = files.read_json(files.root() .. "/" .. key .. ".json")
  if not binding or type(binding.worktree) ~= "string" then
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

function M.valid_key(key)
  return type(key) == "string" and #key == 32 and key:match("^%x+$") ~= nil
end

function M.new_key()
  local bytes, err = uv.random(16)
  if not bytes then
    return nil, err
  end
  return (bytes:gsub(".", function(byte)
    return string.format("%02x", byte:byte())
  end))
end

function M.write(key, binding)
  if not M.valid_key(key) then
    return nil, "Invalid task marker"
  end
  return files.atomic_write(files.root() .. "/" .. key .. ".json", vim.json.encode(binding))
end

local function holds_marker(path, key)
  local ok, lines = pcall(vim.fn.readfile, path)
  return ok and vim.tbl_contains(lines, "<!-- agent-note: " .. key .. " -->")
end

-- Distinguishes a moved note (update the recorded path) from a copy that still
-- shares its marker with the original (refuse, or two notes drive one session).
function M.relocate(key, note)
  local binding, err = M.read(key)
  if not binding then
    return nil, err
  end
  if binding.note == note then
    return "same"
  end
  if binding.note and uv.fs_stat(binding.note) and holds_marker(binding.note, key) then
    return "copy"
  end
  local raw = assert(files.read_json(files.root() .. "/" .. key .. ".json"))
  raw.note = note
  local ok, write_error = M.write(key, raw)
  if not ok then
    return nil, write_error
  end
  return "moved"
end

return M

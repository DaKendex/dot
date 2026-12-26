local M = {}
local uv = vim.uv

local function ensure(dir)
  -- Another Neovim may create the same directory concurrently.
  local ok, err = pcall(vim.fn.mkdir, dir, "p", 448)
  if not ok and vim.fn.isdirectory(dir) ~= 1 then
    error(err)
  end
  uv.fs_chmod(dir, 448)
  return dir
end

function M.root()
  return ensure(vim.fn.stdpath("state") .. "/agent-note")
end

function M.dir(name)
  return ensure(M.root() .. "/" .. name)
end

function M.atomic_write(path, text)
  local fd, tmp = uv.fs_mkstemp(vim.fs.dirname(path) .. "/.tmp-XXXXXX")
  if not fd then
    return nil, tmp
  end
  local count, write_error = uv.fs_write(fd, text, 0)
  local closed, close_error = uv.fs_close(fd)
  if count ~= #text or not closed then
    uv.fs_unlink(tmp)
    return nil, write_error or close_error or "Incomplete state write"
  end
  uv.fs_chmod(tmp, 384)
  local renamed, rename_error = uv.fs_rename(tmp, path)
  if not renamed then
    uv.fs_unlink(tmp)
    return nil, rename_error
  end
  return true
end

function M.read_json(path)
  local ok, value = pcall(function()
    return vim.json.decode(table.concat(vim.fn.readfile(path), "\n"))
  end)
  if not ok or type(value) ~= "table" then
    return nil, "Unreadable state file"
  end
  return value
end

return M

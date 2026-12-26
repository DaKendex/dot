-- Dashboard section and picker over the shared agent thread list.
local backends = require("user.agent_note.backends")
local files = require("user.agent_note.files")
local owner = require("user.agent_note.owner")
local threads = require("user.agent_note.threads")
local M = {}
local uv = vim.uv
local dashboard_limit = 8

local function warn(message)
  vim.notify(message, vim.log.levels.WARN, { title = "Agent note" })
end

local function age(updated)
  local seconds = math.max(0, os.time() - (tonumber(updated) or 0))
  if seconds < 60 then
    return "now"
  elseif seconds < 3600 then
    return math.floor(seconds / 60) .. "m"
  elseif seconds < 86400 then
    return math.floor(seconds / 3600) .. "h"
  end
  return math.floor(seconds / 86400) .. "d"
end

function M.lines(items)
  if #items == 0 then
    return { { text = "No agent threads" } }
  end
  return vim.tbl_map(function(item)
    local backend = backends.get(item.backend)
    local parts = {
      backend and backend.label or tostring(item.backend),
      vim.fs.basename(item.worktree or "?"),
      item.heading or "?",
      item.turn or "idle",
    }
    if item.observation ~= "live" then
      parts[#parts + 1] = item.observation
    end
    if item.missing then
      parts[#parts + 1] = "missing"
    end
    parts[#parts + 1] = age(item.updated)
    return { key = item.key, text = table.concat(parts, "  ") }
  end, items)
end

function M.section()
  local items = threads.list()
  local section = { pane = 2, title = "Agent threads", icon = "󰚩 ", indent = 2, padding = 1 }
  for i, line in ipairs(M.lines(items)) do
    if i > dashboard_limit then
      break
    end
    section[#section + 1] = {
      text = line.text,
      action = line.key and function()
        require("user.agent_note.jump").run(line.key)
      end or nil,
    }
  end
  return section
end

function M.watch(refresh)
  local pending
  local function hint()
    if pending then
      return
    end
    pending = true
    vim.defer_fn(function()
      pending = false
      refresh()
    end, 250)
  end
  local dir = vim.fn.stdpath("state") .. "/agent-note/status"
  local event = vim.fn.isdirectory(dir) == 1 and uv.new_fs_event()
  if event then
    event:start(dir, {}, vim.schedule_wrap(hint))
  end
  local timer = assert(uv.new_timer())
  timer:start(5000, 5000, vim.schedule_wrap(hint))
  local focus = vim.api.nvim_create_autocmd("FocusGained", { callback = hint })
  return function()
    if event then
      event:stop()
      event:close()
    end
    timer:stop()
    timer:close()
    pcall(vim.api.nvim_del_autocmd, focus)
  end
end

function M.forget(item)
  if item.observation == "live" then
    return warn("Thread is open in a live Neovim")
  end
  vim.ui.select({ "Forget", "Cancel" }, { prompt = "Forget this agent thread?" }, function(choice)
    if choice ~= "Forget" then
      return
    end
    local claimed = owner.claim(item.key)
    if not claimed then
      return warn("Thread is open in a live Neovim")
    end
    uv.fs_unlink(files.dir("status") .. "/" .. item.key .. ".json")
    uv.fs_unlink(files.root() .. "/" .. item.key .. ".json")
    owner.release(item.key)
  end)
end

function M.pick()
  local items = threads.list()
  local entries = {}
  for i, line in ipairs(M.lines(items)) do
    if line.key then
      entries[#entries + 1] = {
        text = line.text,
        key = line.key,
        thread = items[i],
        preview = { text = items[i].preview or "", ft = "markdown" },
      }
    end
  end
  Snacks.picker.pick({
    title = "Agent threads",
    items = entries,
    format = "text",
    preview = "preview",
    confirm = function(picker, entry)
      picker:close()
      if entry then
        require("user.agent_note.jump").run(entry.key)
      end
    end,
    actions = {
      forget = function(picker, entry)
        picker:close()
        if entry then
          M.forget(entry.thread)
        end
      end,
    },
    win = { input = { keys = { ["<c-x>"] = { "forget", mode = { "n", "i" } } } } },
  })
end

return M

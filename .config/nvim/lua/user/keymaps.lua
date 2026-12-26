-- set leader key to space
vim.g.mapleader = " "

vim.api.nvim_create_user_command("AgentNote", function(opts)
  local agent_note = require("user.agent_note")
  local buf = vim.api.nvim_get_current_buf()
  if opts.fargs[1] == "resume" then
    local ok, err = agent_note.resume(buf, opts.fargs[2] or "")
    if not ok and err then
      vim.notify(err, vim.log.levels.WARN, { title = "Agent note" })
    end
    return
  end
  agent_note.open(buf)
end, {
  nargs = "*",
  complete = function()
    return { "resume" }
  end,
  desc = "Bind or reopen the agent task in this scratch note",
})

vim.keymap.set("n", "<leader>at", function()
  require("user.agent_note.views").pick()
end, { desc = "Agent threads" })

do
  local stop
  local group = vim.api.nvim_create_augroup("agent_note_dashboard", { clear = true })
  vim.api.nvim_create_autocmd("User", {
    group = group,
    pattern = "SnacksDashboardOpened",
    callback = function()
      if stop then
        stop()
      end
      stop = require("user.agent_note.views").watch(function()
        Snacks.dashboard.update()
      end)
    end,
  })
  vim.api.nvim_create_autocmd("User", {
    group = group,
    pattern = "SnacksDashboardClosed",
    callback = function()
      if stop then
        stop()
        stop = nil
      end
    end,
  })
end

local set = vim.keymap.set -- for conciseness

---------------------
-- General  -------------------
set("n", "<leader><leader>x", "<cmd>source %<CR>", { desc = "Reload current file" }) -- reload current file
set("n", "<leader>L", "<cmd>Lazy<CR>", { desc = "Open Lazy" }) -- open Lazy

set("n", "<leader>nh", "<cmd>nohlsearch<CR>", { desc = "NOHL" }) -- clear search highlights
-- use jk to exit insert mode
set("i", "kj", "<ESC>", { desc = "Exit insert mode with jk" })

-- clear search highlights
set("n", "<leader>nh", ":nohl<CR>", { desc = "Clear search highlights" })

set("v", "J", ":m '>+1<CR>gv=gv")
set("v", "K", ":m '<-2<CR>gv=gv")

-- delete single character without copying into register
set("n", "x", '"_x')

-- increment/decrement numbers
set("n", "<leader>+", "<C-a>", { desc = "Increment number" }) -- increment
set("n", "<leader>-", "<C-x>", { desc = "Decrement number" }) -- decrement

-- window management
set("n", "<leader>sv", "<C-w>v", { desc = "Split window vertically" }) -- split window vertically
set("n", "<leader>sh", "<C-w>s", { desc = "Split window horizontally" }) -- split window horizontally
set("n", "<leader>se", "<C-w>=", { desc = "Make splits equal size" }) -- make split windows equal width & height
set("n", "<leader>sx", "<cmd>close<CR>", { desc = "Close current split" }) -- close current split window

set("n", "<leader>'", "<C-^>", { desc = "Switch to previous buffer" }) -- switch to previous buffer

-- Center the screen on the cursor
set("n", "<C-u>", "<C-u>zz")
set("n", "<C-d>", "<C-d>zz")
set("n", "{", "{zz")
set("n", "}", "}zz")
set("n", "N", "Nzz")
set("n", "n", "nzz")
set("n", "G", "Gzz")
set("n", "gg", "ggzz")
set("n", "<C-i>", "<C-i>zz")
set("n", "<C-o>", "<C-o>zz")
set("n", "%", "%zz")
set("n", "*", "*zz")
set("n", "#", "#zz")

-- Treesitter incremental selection (Neovim built-in API on nightly)
set({ "x", "o" }, "<CR>", function()
  if vim.treesitter.get_parser(nil, nil, { error = false }) then
    require("vim.treesitter._select").select_parent(vim.v.count1)
  else
    vim.lsp.buf.selection_range(vim.v.count1)
  end
end, { desc = "Expand selection" })

set({ "x", "o" }, "<BS>", function()
  if vim.treesitter.get_parser(nil, nil, { error = false }) then
    require("vim.treesitter._select").select_child(vim.v.count1)
  else
    vim.lsp.buf.selection_range(-vim.v.count1)
  end
end, { desc = "Shrink selection" })

-- These mappings control the size of splits (height/width)
set("n", "<M-n>", "<c-w>5>")
set("n", "<M-.>", "<c-w>5<")
set("n", "<M-m>", "<C-W>+")
set("n", "<M-,>", "<C-W>-")

-- Copy file path / filepath to the clipboard
set("n", "<leader>fp", function()
  local filePath = vim.fn.expand("%:~") -- Gets the file path relative to the home directory
  vim.fn.setreg("+", filePath) -- Copy the file path to the clipboard register
  print("File path copied to clipboard: " .. filePath) -- Optional: print message to confirm
end, { desc = "[P]Copy file path to clipboard" })

-- open in finder
set("n", "<leader>fo", function()
  local filePath = vim.fn.expand("%:p") -- Gets the full file path
  vim.fn.system({ "open", "-R", filePath }) -- Opens the file in Finder
end, { desc = "[O]pen file in Finder" })

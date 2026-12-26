local M = {
  "ahmedkhalf/project.nvim",
  event = "VimEnter",
}

function M.config()
  require("project_nvim").setup({
    active = true,
    on_config_done = nil,
    manual_mode = false,
    detection_methods = { "pattern" },
    patterns = { ".git", "_darcs", ".hg", ".bzr", ".svn", "Makefile", "package.json", "pom.xml" },
    ignore_lsp = {},
    exclude_dirs = {},
    show_hidden = false,
    silent_chdir = true,
    -- Per-tab roots, so each project tab opened by <leader>pp keeps its own cwd
    scope_chdir = "tab",
  })

  -- local opts = { noremap = true, silent = true }
  -- local keymap = vim.api.nvim_set_keymap

  -- keymap("n", "<c-p>", ":lua require('telescope').extensions.projects.projects()<CR>", opts)
end

return M

local M = {
  "nvim-treesitter/nvim-treesitter",
  branch = "main",
  lazy = false,
  build = ":TSUpdate",
}

function M.config()
  require("nvim-treesitter").install({
    "bash",
    "csv",
    "dockerfile",
    "git_config",
    "gitignore",
    "go",
    "gomod",
    "graphql",
    "hcl",
    "json",
    "lua",
    "make",
    "markdown",
    "markdown_inline",
    "python",
    "requirements",
    "sql",
    "ssh_config",
    "terraform",
    "toml",
    "tsx",
    "typescript",
    "vim",
    "vimdoc",
    "xml",
    "yaml",
  })
  vim.treesitter.language.register("markdown", "octo")

  vim.api.nvim_create_autocmd("FileType", {
    group = vim.api.nvim_create_augroup("user-treesitter", { clear = true }),
    callback = function(event)
      if vim.treesitter.get_parser(event.buf) then
        vim.treesitter.start(event.buf)
      end
    end,
  })
end

return M

return {
  "NeogitOrg/neogit",
  cmd = "Neogit",
  keys = {
    { "<leader>gs", "<cmd>Neogit<CR>", desc = "[G]it: Neogit [S]tatus" },
    { "<leader>gc", "<cmd>Neogit commit<CR>", desc = "[G]it: Neogit [C]ommit" },
    { "<leader>gp", "<cmd>Neogit pull<CR>", desc = "[G]it: Neogit [P]ull" },
    { "<leader>gP", "<cmd>Neogit push<CR>", desc = "[G]it: Neogit [P]ush" },
  },
  dependencies = {
    "nvim-lua/plenary.nvim", -- required
    "sindrets/diffview.nvim", -- optional - Diff integration
    "nvim-telescope/telescope.nvim", -- optional
  },
  opts = {},
}

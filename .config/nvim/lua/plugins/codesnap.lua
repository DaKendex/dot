local M = {
  "mistricky/codesnap.nvim",
  build = "make",
  cmd = "CodeSnap",
  keys = {
    {
      "<leader>cc",
      "<cmd>CodeSnap<cr>",
      mode = "x",
      desc = "Save selected code snapshot into clipboard",
    },
  },
}

function M.config()
  require("codesnap").setup({
    snapshot_config = {
      background = {
        stops = {
          { position = 0, color = "#1f2335" },
          { position = 1, color = "#1f2335" },
        },
      },
      code_config = { breadcrumbs = { enable = true } },
      watermark = { content = "DaKendex" },
    },
  })
end

return M

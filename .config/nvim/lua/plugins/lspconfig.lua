return {
  "neovim/nvim-lspconfig",
  event = { "BufReadPre", "BufNewFile" },

  dependencies = {
    "WhoIsSethDaniel/mason-tool-installer.nvim",
    "mason-org/mason-lspconfig.nvim",
    { "mason-org/mason.nvim", opts = {} },
    {
      "j-hui/fidget.nvim",
      opts = { notification = { window = { winblend = 0, align = "top" } } },
    },
    "saghen/blink.cmp",
  },

  config = function()
    -- LSP keymaps on attach
    vim.api.nvim_create_autocmd("LspAttach", {
      group = vim.api.nvim_create_augroup("nvim-lsp-attach", { clear = true }),
      callback = function(event)
        local map = function(keys, func, desc, mode)
          mode = mode or "n"
          vim.keymap.set(mode, keys, func, { buffer = event.buf, desc = "LSP: " .. desc })
        end

        local function telescope(picker)
          return function()
            require("telescope.builtin")[picker]()
          end
        end

        -- Go to navigation
        map("gD", vim.lsp.buf.declaration, "[G]oto [D]eclaration")
        map("gd", telescope("lsp_definitions"), "[G]oto [D]efinition")
        map("gr", telescope("lsp_references"), "[G]oto [R]eferences")
        map("gI", telescope("lsp_implementations"), "[G]oto [I]mplementation")
        map("<leader>D", telescope("lsp_type_definitions"), "Type [D]efinition")

        -- Symbols
        map("<leader>ds", telescope("lsp_document_symbols"), "[D]ocument [S]ymbols")
        map("<leader>ws", telescope("lsp_dynamic_workspace_symbols"), "[W]orkspace [S]ymbols")

        -- Actions
        map("<leader>rn", vim.lsp.buf.rename, "[R]e[n]ame")
        map("<leader>la", vim.lsp.buf.code_action, "[L]ist [A]ctions", { "n", "x" })
        -- map("<leader>lf", vim.lsp.buf.format, "[L]SP [F]ormat", { "n", "v" })
        map("<leader>lf", function()
          require("conform").format({
            async = false,
            lsp_format = "fallback",
          })
        end, "[L]SP [F]ormat", { "n", "v" })

        -- Info and diagnostics
        map("K", vim.lsp.buf.hover, "Hover Documentation")
        map("<leader>li", "<cmd>checkhealth vim.lsp<CR>", "LSP [I]nfo")
        map("gl", vim.diagnostic.open_float, "[G]utter [L]ine Diagnostics")

        -- Optional: Uncomment for inlay hints or conditional formatting
        -- local client = vim.lsp.get_client_by_id(event.data.client_id)
        -- if client.supports_method("textDocument/inlayHint") then
        --   vim.lsp.inlay_hint.enable(true)
        -- end
      end,
    })

    local servers = {
      lua_ls = {
        settings = {
          Lua = {
            diagnostics = {
              globals = { "vim", "Snacks" },
            },
            runtime = {
              version = "LuaJIT",
            },
          },
          workspace = {
            checkThirdParty = false,
            library = {
              [vim.fn.expand("$VIMRUNTIME/lua")] = true,
              [vim.fn.stdpath("config") .. "/lua"] = true,
            },
          },
        },
      },
      bashls = {
        filetypes = { "sh", "zsh" },
      },
      gopls = {},
      terraformls = {},
      tflint = {},
      jsonls = {
        settings = {
          json = {
            schemas = require("schemastore").json.schemas(),
          },
        },
      },
      yamlls = {
        settings = {
          yaml = {
            schemas = require("schemastore").yaml.schemas(),
            format = { enable = true },
            validate = true,
          },
        },
      },

      tailwindcss = {
        filetypes = {
          "astro",
          "javascript",
          "javascriptreact",
          "javascript.jsx",
          "typescript",
          "typescriptreact",
          "typescript.tsx",
        },
      },

      -- harper_ls = {
      --   settings = {
      --     ["harper-ls"] = {
      --       linters = {
      --         SpellCheck = false,
      --         SentenceCapitalization = false,
      --       },
      --     },
      --   },
      --   filetypes = { "gitcommit", "markdown" },
      -- },
      taplo = {},
      omnisharp = {},
      cssls = {},
      eslint = {},
      groovyls = {},
      ts_ls = {},
      html = {},
      pyright = {},
    }

    vim.lsp.config("*", { capabilities = require("blink.cmp").get_lsp_capabilities() })
    for server_name, config in pairs(servers) do
      vim.lsp.config(server_name, config)
    end

    require("mason-lspconfig").setup({ automatic_enable = vim.tbl_keys(servers) })
    local ensure_installed = vim.tbl_keys(servers)
    vim.list_extend(ensure_installed, { "goimports-reviser", "golines", "shfmt" })
    require("mason-tool-installer").setup({ ensure_installed = ensure_installed })
  end,
}

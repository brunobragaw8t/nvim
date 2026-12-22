return {
  "neovim/nvim-lspconfig",
  dependencies = {
    -- Automatically install LSPs and related tools to stdpath for Neovim
    -- Mason must be loaded before its dependents so we need to set it up here.
    -- NOTE: `opts = {}` is the same as calling `require('mason').setup({})`
    { "mason-org/mason.nvim", opts = {} },
    "mason-org/mason-lspconfig.nvim",
    "WhoIsSethDaniel/mason-tool-installer.nvim",
    { "j-hui/fidget.nvim", opts = {} },
    "saghen/blink.cmp",
  },
  config = function()
    --  This function gets run when an LSP attaches to a particular buffer.
    --    That is to say, every time a new file is opened that is associated with
    --    an lsp (for example, opening `main.rs` is associated with `rust_analyzer`) this
    --    function will be executed to configure the current buffer
    vim.api.nvim_create_autocmd("LspAttach", {
      group = vim.api.nvim_create_augroup("lsp-attach-augroup", { clear = true }),
      callback = function(event)
        local map = function(keys, func, desc, mode)
          mode = mode or "n"
          vim.keymap.set(mode, keys, func, { buffer = event.buf, desc = "LSP: " .. desc })
        end

        map("gd", require("telescope.builtin").lsp_definitions, "Go to definition(s)")
        map("gD", vim.lsp.buf.declaration, "Go to declaration")
        map("grr", require("telescope.builtin").lsp_references, "vim.lsp.buf.references using Telescope")
        map("gvr", function()
          local filename = vim.fn.fnamemodify(vim.fn.expand("%"), ":t:r")
          require("telescope.builtin").live_grep({
            default_text = "<" .. filename,
            prompt_title = "Vue References",
          })
        end, "Vue references by file name")
        --  Useful when your language has ways of declaring types without an actual implementation.
        -- map('gi', require('telescope.builtin').lsp_implementations, 'Open implementations using Telescope')
        map("gs", require("telescope.builtin").lsp_document_symbols, "vim.lsp.buf.document_symbol using Telescope")
        map(
          "gS",
          require("telescope.builtin").lsp_dynamic_workspace_symbols,
          "vim.lsp.buf.document_symbol on whole workspace using Telescope"
        )
        local function jump_diagnostic(count)
          return function()
            vim.diagnostic.jump({
              count = count,
              on_jump = function(_, bufnr)
                vim.diagnostic.open_float({ bufnr = bufnr, scope = "cursor", focus = false })
              end,
            })
          end
        end
        map("`", jump_diagnostic(1), "Go to next diagnostic")
        map("~", jump_diagnostic(-1), "Go to previous diagnostic")

        local client = vim.lsp.get_client_by_id(event.data.client_id)

        if client and client:supports_method(vim.lsp.protocol.Methods.textDocument_inlayHint, event.buf) then
          map("<Leader>th", function()
            vim.lsp.inlay_hint.enable(not vim.lsp.inlay_hint.is_enabled({ bufnr = event.buf }))
          end, "Toggle inlay hints")
        end

        local function organize_imports()
          local ft = vim.bo.filetype:gsub("react$", "")

          if not vim.tbl_contains({ "javascript", "typescript" }, ft) then
            print("Organize imports only works for JavaScript and TypeScript files.")
            return
          end

          local ok = vim.lsp.buf_request_sync(event.buf, "workspace/executeCommand", {
            command = (ft .. ".organizeImports"),
            arguments = { vim.api.nvim_buf_get_name(event.buf) },
          }, 3000)

          if not ok then
            print("Command timeout or failed to complete.")
          end
        end

        map("goi", organize_imports, "Organize imports")

        -- Highlight currently hovered symbol
        if client and client:supports_method(vim.lsp.protocol.Methods.textDocument_documentHighlight, event.buf) then
          local highlight_augroup = vim.api.nvim_create_augroup("lsp-highlight-group", { clear = false })
          vim.api.nvim_create_autocmd({ "CursorHold", "CursorHoldI" }, {
            buffer = event.buf,
            group = highlight_augroup,
            callback = vim.lsp.buf.document_highlight,
          })

          vim.api.nvim_create_autocmd({ "CursorMoved", "CursorMovedI" }, {
            buffer = event.buf,
            group = highlight_augroup,
            callback = vim.lsp.buf.clear_references,
          })

          vim.api.nvim_create_autocmd("LspDetach", {
            group = vim.api.nvim_create_augroup("lsp-detach-group", { clear = true }),
            callback = function(event2)
              vim.lsp.buf.clear_references()
              vim.api.nvim_clear_autocmds({ group = "lsp-highlight-group", buffer = event2.buf })
            end,
          })
        end

        if client and client.name == "eslint" then
          vim.api.nvim_create_autocmd("BufWritePre", {
            buffer = event.buf,
            command = "LspEslintFixAll",
          })
        end
      end,
    })

    -- Diagnostic Config
    -- See :help vim.diagnostic.Opts
    vim.diagnostic.config({
      severity_sort = true,
      float = { border = "rounded", source = "if_many" },
      underline = { severity = vim.diagnostic.severity.ERROR },
      signs = vim.g.have_nerd_font and {
        text = {
          [vim.diagnostic.severity.ERROR] = "󰅚 ",
          [vim.diagnostic.severity.WARN] = "󰀪 ",
          [vim.diagnostic.severity.INFO] = "󰋽 ",
          [vim.diagnostic.severity.HINT] = "󰌶 ",
        },
      } or {},
      virtual_text = {
        source = "if_many",
        spacing = 2,
        format = function(diagnostic)
          local diagnostic_message = {
            [vim.diagnostic.severity.ERROR] = diagnostic.message,
            [vim.diagnostic.severity.WARN] = diagnostic.message,
            [vim.diagnostic.severity.INFO] = diagnostic.message,
            [vim.diagnostic.severity.HINT] = diagnostic.message,
          }
          return diagnostic_message[diagnostic.severity]
        end,
      },
    })

    -- Broadcast blink capabilities to LSP servers
    local capabilities = require("blink.cmp").get_lsp_capabilities()

    -- Enable the following language servers. Available keys are:
    --  - cmd (table): Override the default command used to start the server
    --  - filetypes (table): Override the default list of associated filetypes for the server
    --  - capabilities (table): Override fields in capabilities. Can be used to disable certain LSP features.
    --  - settings (table): Override the default settings passed when initializing the server.
    --        For example, to see the options for `lua_ls`, you could go to: https://luals.github.io/wiki/settings/
    local servers = {
      -- `:help lspconfig-all` for a list of all the pre-configured LSPs
      lua_ls = {
        -- cmd = { ... },
        -- filetypes = { ... },
        -- capabilities = {},
        settings = {
          Lua = {
            completion = {
              callSnippet = "Replace",
            },
            -- You can toggle below to ignore Lua_LS's noisy `missing-fields` warnings
            -- diagnostics = { disable = { 'missing-fields' } },
          },
        },
      },
      cssls = {},
      jsonls = {},
      tombi = {},
      rust_analyzer = {
        settings = {
          ["rust-analyzer"] = {
            check = { command = "clippy" },
          },
        },
      },
      eslint = {},
      tailwindcss = {},
      ols = {},
    }

    -- Ensure the servers and tools above are installed
    --
    -- To check the current status of installed tools and/or manually install
    -- run :Mason
    local ensure_installed = vim.tbl_keys(servers or {})
    vim.list_extend(ensure_installed, {
      "stylua",
      "prettierd",
      "oxfmt",
      "mdformat",
      "vue_ls", -- LSP listed here because it's not set in servers table
      "vtsls", -- LSP listed here because it's not set in servers table
    })
    require("mason-tool-installer").setup({ ensure_installed = ensure_installed })

    for name, server in pairs(servers) do
      server.capabilities = vim.tbl_deep_extend("force", {}, capabilities, server.capabilities or {})
      vim.lsp.config(name, server)
    end
    require("mason-lspconfig").setup({ automatic_enable = { exclude = { "taplo" } } })

    local vue_language_server_path = vim.fn.stdpath("data")
      .. "/mason/packages/vue-language-server/node_modules/@vue/language-server"
    local vue_plugin = {
      name = "@vue/typescript-plugin",
      location = vue_language_server_path,
      languages = { "vue" },
      configNamespace = "typescript",
    }

    vim.lsp.config("vtsls", {
      settings = {
        vtsls = {
          tsserver = {
            globalPlugins = {
              vue_plugin,
            },
          },
        },
      },
      filetypes = { "typescript", "javascript", "javascriptreact", "typescriptreact", "vue" },
    })

    vim.lsp.enable("vue_ls")
    vim.lsp.enable("vtsls")
  end,
}

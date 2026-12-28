return {
  'neovim/nvim-lspconfig',
  event = 'VeryLazy',

  dependencies = {
    { 'williamboman/mason.nvim',                   event = 'BufReadPre', config = true },
    { 'williamboman/mason-lspconfig.nvim',         event = 'BufRead' },
    { 'WhoIsSethDaniel/mason-tool-installer.nvim', event = 'BufRead' },
    { 'j-hui/fidget.nvim',                         event = 'BufRead',    opts = {} },
    { 'saghen/blink.cmp',                          event = 'BufRead' },
  },

  config = function()
    local highlight_on = true

    local function toggle_highlight()
      highlight_on = not highlight_on
      vim.lsp.buf.clear_references()

      vim.notify('LSP reference highlighting: ' .. (highlight_on and 'ON' or 'OFF'))
    end

    vim.keymap.set('n', '<leader>ts', toggle_highlight, {
      desc = '[T]oggle reference [S]elect highlighting',
    })

    vim.api.nvim_set_hl(0, 'LspReferenceText', { undercurl = false, fg = '#d7c483', bg = '#685742' })
    vim.api.nvim_set_hl(0, 'LspReferenceRead', { undercurl = false, fg = '#d7c483', bg = '#685742' })
    vim.api.nvim_set_hl(0, 'LspReferenceWrite', { undercurl = false, fg = '#d7c483', bg = '#685742' })

    vim.api.nvim_create_autocmd('LspAttach', {
      group = vim.api.nvim_create_augroup('user-lsp-attach', {
        clear = true,
      }),

      callback = function(event)
        local client = vim.lsp.get_client_by_id(event.data.client_id)

        if not client then
          return
        end

        -- Disable semantic tokens.
        client.server_capabilities.semanticTokensProvider = nil

        local function map(keys, func, desc, mode)
          mode = mode or 'n'

          vim.keymap.set(mode, keys, func, {
            buffer = event.buf,
            desc = desc,
          })
        end

        map('gd', require('telescope.builtin').lsp_definitions, '[G]oto [D]efinition')

        map('gr', require('telescope.builtin').lsp_references, '[G]oto [R]eferences')

        map('gI', require('telescope.builtin').lsp_implementations, '[G]oto [I]mplementation')

        map('gt', require('telescope.builtin').lsp_type_definitions, '[G]oto [T]ype definition')

        map('<leader>ws', require('telescope.builtin').lsp_dynamic_workspace_symbols, '[W]orkspace [S]ymbols')

        map('<leader>rn', vim.lsp.buf.rename, '[R]e-[N]ame')

        map('<leader>ca', vim.lsp.buf.code_action, '[C]ode [A]ction', { 'n', 'x' })

        map('<leader>ce', vim.diagnostic.open_float, '[C]ode [E]rrors', { 'n', 'x' })

        map('gD', vim.lsp.buf.declaration, '[G]oto [D]eclaration')

        if client:supports_method(vim.lsp.protocol.Methods.textDocument_documentHighlight, event.buf) then
          local highlight_augroup = vim.api.nvim_create_augroup('user-lsp-highlight', { clear = false })

          vim.api.nvim_create_autocmd({ 'CursorHold', 'CursorHoldI' }, {
            buffer = event.buf,
            group = highlight_augroup,

            callback = function()
              if highlight_on then
                vim.lsp.buf.document_highlight()
              end
            end,
          })

          vim.api.nvim_create_autocmd({ 'CursorMoved', 'CursorMovedI' }, {
            buffer = event.buf,
            group = highlight_augroup,
            callback = vim.lsp.buf.clear_references,
          })

          vim.api.nvim_create_autocmd('LspDetach', {
            group = vim.api.nvim_create_augroup('user-lsp-detach', { clear = true }),

            callback = function(event2)
              vim.lsp.buf.clear_references()

              vim.api.nvim_clear_autocmds {
                group = 'user-lsp-highlight',
                buffer = event2.buf,
              }
            end,
          })
        end
      end,
    })

    local capabilities = require('blink.cmp').get_lsp_capabilities()

    local servers = {
      glsl_analyzer = {
        filetypes = { 'glsl', 'conf', 'shader', 'gdshader', 'vert', 'frag' },
      },

      typos_lsp = {
        filetypes = { 'a', 'b', 'c', 'd', 'e', 'f', 'g', 'h', 'i', 'j', 'k', 'l', 'm', 'n', 'o', 'p', 'q', 'r', 's', 't', 'u', 'v', 'w', 'x', 'y', 'z' },
      },

      codelldb = {
        filetypes = { 'rs' },
      },

      cssls = {
        filetypes = {
          'css',
          'scss',
        },
      },

      basedpyright = {
      },
      html = {
        filetypes = {
          'html',
        },
      },

      tailwindcss = {
        filetypes = {
          'html',
        },

        workspace_required = false,

        capabilities = capabilities,
      },

      fixjson = {
        filetypes = {
          'json',
        },
      },
      lua_ls = {
        capabilities = capabilities,

        settings = {
          Lua = {
            completion = {},

            diagnostics = {
              disable = {
                'missing-fields',
              },
            },

            workspace = {
              library = {
                [vim.fn.expand '$VIMRUNTIME/lua'] = true,
                [vim.fn.expand '$VIMRUNTIME/lua/vim/lsp'] = true,
                [vim.fn.stdpath 'data' .. '/lazy/ui/nvchad_types'] = true,
                [vim.fn.stdpath 'data' .. '/lazy/lazy.nvim/lua/lazy'] = true,
              },

              maxPreload = 100000,
              preloadFileSize = 10000,
            },
          },
        },
      },
    }

    require('mason').setup {
      registries = {
        'github:mason-org/mason-registry',
      },
    }

    local ensure_installed = vim.tbl_keys(servers)

    vim.list_extend(ensure_installed, {
      'stylua',
      'ruff',
      'rust-analyzer',
    })

    require('mason-tool-installer').setup {
      ensure_installed = ensure_installed,
    }

    for server_name, server_config in pairs(servers) do
      vim.lsp.config(server_name, server_config)
      vim.lsp.enable(server_name)
    end
  end,
}

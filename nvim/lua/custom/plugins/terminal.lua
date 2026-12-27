return {
  'rebelot/terminal.nvim',
  event = 'VeryLazy',
  config = function()
    local map = vim.keymap.set
    local cmd = vim.api.nvim_create_autocmd

    require('terminal').setup {
      autoclose = true,
      layout = {
        open_cmd = 'float',
        -- border = "rounded",
        height = 0.97,
        width = 1.0,
      },
    }

    TabTerm = {}
    for _, tab in ipairs(vim.api.nvim_list_tabpages()) do
      TabTerm[tab] = { is_on = false, last_mode_terminal = true }
    end

    cmd('TabNewEntered', {
      callback = function()
        TabTerm[vim.api.nvim_get_current_tabpage()] = { is_on = false, last_mode_terminal = true }
      end,
    })
    cmd('TermClose', {
      callback = function()
        local buf = vim.api.nvim_get_current_buf()
        for _, tab in ipairs(vim.api.nvim_list_tabpages()) do
          local wins = vim.api.nvim_tabpage_list_wins(tab)
          for _, win in ipairs(wins) do
            if vim.api.nvim_win_get_buf(win) == buf then
              TabTerm[tab] = { is_on = false, id = nil }
              return
            end
          end
        end
      end,
    })

    vim.keymap.set('n', '<F9>', function()
      local str = 'current page: ' .. vim.api.nvim_get_current_tabpage() .. '\n'
      for index, value in pairs(TabTerm) do
        str = str .. 'indent of the tabterm: ' .. index .. '\n'
        for ind, val in pairs(value) do
          str = str .. 'tabterm element ind/val: ' .. ind .. ' ' .. tostring(val) .. '\n'
        end
      end
      vim.notify(str)
    end, {})
    vim.keymap.set('n', '<F8>', function()
      require('terminal').cycle(1)
    end, {})
    -- toggle fn for kemap
    local toggle_term = function()
      local tab_id = vim.api.nvim_get_current_tabpage()

      -- Ensure the tab's state table exists (safety net)
      if not TabTerm[tab_id] then
        TabTerm[tab_id] = { is_on = false, last_mode_terminal = true }
      end

      TabTerm[tab_id].is_on = not TabTerm[tab_id].is_on

      if not TabTerm[tab_id].is_on then
        -- Record mode BEFORE closing
        local current_mode = vim.api.nvim_get_mode().mode
        TabTerm[tab_id].last_mode_terminal = (current_mode == 't')
        require('terminal').close()
        return
      end

      -- Open terminal (create if needed)
      if TabTerm[tab_id].id == nil then
        require('terminal').run ''
        TabTerm[tab_id].id = require('terminal').current_term_index()
      else
        require('terminal').open(TabTerm[tab_id].id)
      end

      -- Restore previous mode
      if TabTerm[tab_id].last_mode_terminal ~= false then
        local keys = vim.api.nvim_replace_termcodes('a', true, true, true)
        vim.api.nvim_feedkeys(keys, 'm', false)
      end
    end
    map('n', '<A-n>', toggle_term, { noremap = true, silent = true, desc = '[T]oggle [T]erminal' })
    -- map('t', '<leader>tt', toggle_term, { noremap = true, silent = true, desc = '[T]oggle [T]erminal' })
    map('t', '<A-n>', toggle_term, { noremap = true, silent = true, desc = '[T]oggle [T]erminal' })

    map('t', '<A-;>', '<C-\\><C-n>:', { noremap = true, silent = true })

    local function cd_command(path)
      if vim.fn.has 'win32' == 1 then
        return 'cd /d "' .. path .. '"'
      end
      return 'cd -- ' .. vim.fn.shellescape(path)
    end

    local function buffer_cwd()
      local tab_id = vim.api.nvim_get_current_tabpage()
      local buffers = { vim.api.nvim_get_current_buf() }
      for _, win in ipairs(vim.api.nvim_tabpage_list_wins(tab_id)) do
        buffers[#buffers + 1] = vim.api.nvim_win_get_buf(win)
      end

      for _, buffer in ipairs(buffers) do
        if vim.bo[buffer].buftype == '' then
          local name = vim.api.nvim_buf_get_name(buffer)
          if name ~= '' then
            return vim.fs.dirname(name)
          end
        end
      end

      return vim.fn.getcwd()
    end

    local function change_cwd()
      local cwd = buffer_cwd()
      vim.api.nvim_set_current_dir(cwd)

      local tab_id = vim.api.nvim_get_current_tabpage()
      local term = TabTerm[tab_id]
      if term and term.is_on then
        OpenTermThen(cd_command(cwd) .. '<cr>')
      end
    end

    vim.keymap.set('n', '<A-c><A-d>', change_cwd, { desc = '[C]urrent [D]irectory' })
    vim.keymap.set('n', '<A-c>d', change_cwd, { desc = '[C]urrent [D]irectory' })

    local function change_terminal_cwd()
      local cwd = buffer_cwd()
      vim.api.nvim_set_current_dir(cwd)
      local keys = vim.api.nvim_replace_termcodes(cd_command(cwd) .. '<cr>', true, true, true)
      vim.api.nvim_feedkeys(keys, 'm', false)
    end

    map('t', '<A-c><A-d>', change_terminal_cwd, { noremap = true, silent = true })
    map('t', '<A-c>d', change_terminal_cwd, { noremap = true, silent = true })

    -- NOTE: new tab with terminal
    vim.api.nvim_create_user_command('TTerm', function()
      vim.cmd 'tabnew'
      vim.cmd 'terminal'
    end, {})
    vim.api.nvim_create_user_command('TTerm2', function()
      vim.cmd 'tabnew'
      vim.cmd 'terminal'
      vim.cmd 'split'
      vim.cmd 'terminal'
    end, {})
    vim.api.nvim_create_user_command('TTerm3', function()
      vim.cmd 'tabnew'
      vim.cmd 'terminal'
      vim.cmd 'split'
      vim.cmd 'terminal'
      vim.cmd 'vsplit'
      vim.cmd 'terminal'
    end, {})
    vim.api.nvim_create_user_command('TTerm4', function()
      vim.cmd 'tabnew'
      vim.cmd 'terminal'
      vim.cmd 'split'
      vim.cmd 'terminal'
      vim.cmd 'vsplit'
      vim.cmd 'terminal'

      local keys = vim.api.nvim_replace_termcodes('<C-w>k:vsplit<cr>:terminal<cr>', true, true, true)
      vim.api.nvim_feedkeys(keys, 'm', false)
    end, {})

    -- NOTE: Go Back
    vim.keymap.set('t', '<A-b>', function()
      OpenTermThen 'cd ..<cr>'
    end, { desc = 'cd [B]ack' })

    vim.keymap.set('n', '<A-b>', function()
      local tab_id = vim.api.nvim_get_current_tabpage()
      local term = TabTerm[tab_id]
      if term.is_on then
        OpenTermThen 'cd ..<cr>'
      else
        vim.cmd 'cd ..'
        vim.cmd 'cd'
      end
    end, { desc = 'cd [B]ack' })

    -- open if needed and focus terminal
    OpenTermOrNot = function()
      local tab_id = vim.api.nvim_get_current_tabpage()
      local already_on = TabTerm[tab_id].is_on
      if not already_on then
        TabTerm[tab_id].is_on = true
        if TabTerm[tab_id].id == nil then
          require('terminal').run ''
          TabTerm[tab_id].id = require('terminal').current_term_index()
        else
          require('terminal').open(TabTerm[tab_id].id)
        end
      end
      local keys = vim.api.nvim_replace_termcodes('<C-\\><C-n>a<CR>', true, true, true)
      vim.api.nvim_feedkeys(keys, 'm', false)
    end
    OpenTermThen = function(keys)
      OpenTermOrNot()
      local key = vim.api.nvim_replace_termcodes(keys, true, true, true)
      vim.api.nvim_feedkeys(key, 'm', false)
    end
  end,
}

-- map('n', '<leader>nt', '<C-w>99l<C-w>99k<C-w>o:8 split<CR>:term<CR>', { noremap = true, silent = true, desc = '[N]ew [T]erminal tile' })

-- return {
--   'akinsho/toggleterm.nvim',
--   event = 'VeryLazy',
--   version = '*',
--   opts = {
--     size = 200,
--     open_mapping = [[<leader>tt]],
--     hide_numbers = false,
--     autochdir = true,
--     persistent_size = false,
--     start_in_insert = true,
--     insert_mappings = false,  -- whether or not the open mapping applies in insert mode
--     terminal_mappings = true, -- whether or not the open mapping applies in the opened terminals
--     direction = 'vertical',
--   },
-- }

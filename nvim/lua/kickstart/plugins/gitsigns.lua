-- Adds git related signs to the gutter, as well as utilities for managing changes
-- NOTE: gitsigns is already included in init.lua but contains only the base
-- config. This will add also the recommended keymaps.

return {
  {
    'lewis6991/gitsigns.nvim',
    -- Disabled: in very large repos (e.g. kimchi-dev) gitsigns' git diff/blame
    -- work is too slow and makes `:qa!` hang for several seconds.
    enabled = false,
    opts = {
      -- Keep current-line blame off by default. It spawns a full-file
      -- `git blame` in the background, and Neovim can wait for that job to
      -- finish before exiting, making `:qa!` hang for seconds in large repos.
      -- You can still toggle it on demand with `<leader>tb`.
      current_line_blame = false,
      -- Don't auto-attach to every buffer. The snacks picker/explorer buffers
      -- can trigger gitsigns to run expensive git operations on the directory
      -- or previewed files, causing the file picker to freeze on `nvim .`.
      auto_attach = false,
      -- Disable the git-directory watcher. It opens a watcher per buffer and
      -- runs expensive git operations on shutdown/buffer-close, which causes
      -- `:qa!` to hang for many seconds in large repos (gitsigns#1328).
      watch_gitdir = { enabled = false },
      on_attach = function(bufnr)
        local gitsigns = require 'gitsigns'

        local function map(mode, l, r, opts)
          opts = opts or {}
          opts.buffer = bufnr
          vim.keymap.set(mode, l, r, opts)
        end

        -- Navigation
        map('n', ']c', function()
          if vim.wo.diff then
            vim.cmd.normal { ']c', bang = true }
          else
            gitsigns.nav_hunk 'next'
          end
        end, { desc = 'Jump to next git [c]hange' })

        map('n', '[c', function()
          if vim.wo.diff then
            vim.cmd.normal { '[c', bang = true }
          else
            gitsigns.nav_hunk 'prev'
          end
        end, { desc = 'Jump to previous git [c]hange' })

        -- Actions
        -- visual mode
        map('v', '<leader>hs', function()
          gitsigns.stage_hunk { vim.fn.line '.', vim.fn.line 'v' }
        end, { desc = 'git [s]tage hunk' })
        map('v', '<leader>hr', function()
          gitsigns.reset_hunk { vim.fn.line '.', vim.fn.line 'v' }
        end, { desc = 'git [r]eset hunk' })
        -- normal mode
        map('n', '<leader>hs', gitsigns.stage_hunk, { desc = 'git [s]tage hunk' })
        map('n', '<leader>hr', gitsigns.reset_hunk, { desc = 'git [r]eset hunk' })
        map('n', '<leader>hS', gitsigns.stage_buffer, { desc = 'git [S]tage buffer' })
        map('n', '<leader>hu', gitsigns.stage_hunk, { desc = 'git [u]ndo stage hunk' })
        map('n', '<leader>hR', gitsigns.reset_buffer, { desc = 'git [R]eset buffer' })
        map('n', '<leader>hp', gitsigns.preview_hunk, { desc = 'git [p]review hunk' })
        map('n', '<leader>hb', gitsigns.blame_line, { desc = 'git [b]lame line' })
        map('n', '<leader>hd', gitsigns.diffthis, { desc = 'git [d]iff against index' })
        map('n', '<leader>hD', function()
          gitsigns.diffthis '@'
        end, { desc = 'git [D]iff against last commit' })
        -- Toggles
        map('n', '<leader>tb', gitsigns.toggle_current_line_blame, { desc = '[T]oggle git show [b]lame line' })
        map('n', '<leader>tD', gitsigns.preview_hunk_inline, { desc = '[T]oggle git show [D]eleted' })
      end,
    },
    config = function(_, opts)
      require('gitsigns').setup(opts)

      -- Manually attach gitsigns only to real file buffers. This prevents it
      -- from running on snacks picker/explorer buffers, directory buffers, or
      -- other special windows.
      vim.api.nvim_create_autocmd('BufReadPost', {
        group = vim.api.nvim_create_augroup('UserGitsignsAttach', {}),
        callback = function(args)
          local buf = args.buf
          local ft = vim.bo[buf].filetype
          local name = vim.api.nvim_buf_get_name(buf)
          if
            vim.bo[buf].buftype == ''
            and name ~= ''
            and vim.fn.isdirectory(name) == 0
            and not (ft and ft:match('^snacks_'))
          then
            require('gitsigns').attach(buf)
          end
        end,
      })
    end,
  },
}

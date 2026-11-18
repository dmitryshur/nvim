return {
  'lewis6991/gitsigns.nvim',
  event = { 'BufReadPre', 'BufNewFile' },
  opts = {
    on_attach = function(bufnr)
      local gitsigns = require('gitsigns')

      local map = function(mode, keys, func, desc)
        vim.keymap.set(mode, keys, func, { buffer = bufnr, desc = 'Git: ' .. desc })
      end

      -- Jump between hunks; fall back to normal ]c/[c behavior in diff mode
      local next_hunk = function()
        if vim.wo.diff then
          vim.cmd.normal { ']c', bang = true }
        else
          gitsigns.nav_hunk('next')
        end
      end
      local prev_hunk = function()
        if vim.wo.diff then
          vim.cmd.normal { '[c', bang = true }
        else
          gitsigns.nav_hunk('prev')
        end
      end
      map('n', ']h', next_hunk, 'Next hunk')
      map('n', '[h', prev_hunk, 'Previous hunk')

      -- Show the diff for the whole buffer inline: highlight added/changed
      -- lines, render deleted lines as virtual lines, word-level diff.
      local toggle_inline_diff = function()
        gitsigns.toggle_linehl()
        gitsigns.toggle_deleted()
        gitsigns.toggle_word_diff()
      end
      map('n', '<leader>gc', toggle_inline_diff, 'Toggle inline diff (all hunks)')
      map('n', 'hs', gitsigns.stage_hunk, 'Stage hunk (again to unstage)')
      map('n', 'hr', gitsigns.reset_hunk, 'Reset hunk')
      -- Same action on the <leader>g* git prefix. Note this does not shadow the
      -- built-in `g-` (older text state): that's a bare `g-`, this is the
      -- three-key sequence <leader>g-.
      map('n', '<leader>g-', gitsigns.reset_hunk, 'Reset hunk')
      map('n', '<leader>hb', gitsigns.blame_line, 'Blame line')
    end,
  },
  config = function(_, opts)
    require('gitsigns').setup(opts)

    -- `Gitsigns blame` hangs cursor-sync autocmds on the blamed file's buffer
    -- (group GitsignsBlame) and never removes them when the split closes. They
    -- go on moving the original window's cursor to a saved line whenever that
    -- buffer is entered anywhere, and once the window shows a shorter file that
    -- fails with "Invalid cursor line: out of range" -- CodeDiff opening the
    -- file was what surfaced it. Drop the group along with the split, however
    -- it closes. Scheduled because gitsigns' own WinClosed autocmd in that group
    -- restores the source window's scrollbind, wrap and folds, and deleting the
    -- group mid-event would skip it.
    vim.api.nvim_create_autocmd('WinClosed', {
      group = vim.api.nvim_create_augroup('gitsigns-blame-cleanup', { clear = true }),
      callback = function(args)
        local win = tonumber(args.match)
        if not (win and vim.api.nvim_win_is_valid(win)) then
          return
        end
        if vim.bo[vim.api.nvim_win_get_buf(win)].filetype ~= 'gitsigns-blame' then
          return
        end
        vim.schedule(function()
          pcall(vim.api.nvim_del_augroup_by_name, 'GitsignsBlame')
        end)
      end,
    })
  end,
}

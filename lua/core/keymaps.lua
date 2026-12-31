vim.g.mapleader = ' '
vim.g.maplocalleader = ' '

-- Neovim 0.11+ ships built-in gr* LSP mappings; delete them so `gr` (references)
-- fires instantly instead of waiting timeoutlen for a second key.
for _, lhs in ipairs { 'grn', 'grr', 'gri', 'gra', 'grt', 'grx' } do
  pcall(vim.keymap.del, 'n', lhs)
end
pcall(vim.keymap.del, 'x', 'gra')

-- Two separate lists, deliberately kept apart. Diagnostics go to the *location*
-- list, which is per-window and driven by `:lnext` / `:lopen`. The quickfix list
-- is global, and telescope's <C-q> is what fills it -- so keeping diagnostics out
-- of it means a picker's results aren't clobbered every time you list diagnostics.
--
-- Both toggle explicitly. `vim.diagnostic.setloclist` looks like it toggles on its
-- own, but only by accident: it opens with `:lwindow` and leaves the cursor in the
-- new window, so a second press runs against the location window itself, finds no
-- diagnostics there, and `:lwindow` closes an empty list. Press it from the code
-- window instead and it stays open. `getloclist`/`getqflist` with `winid = 0`
-- report the window showing each list, or 0 when it isn't open.
local toggle_loclist = function()
  if vim.fn.getloclist(0, { winid = 0 }).winid ~= 0 then
    vim.cmd.lclose()
  else
    -- Silently does nothing when the buffer is clean -- `:lwindow` won't open an
    -- empty list, which is the behaviour we want anyway.
    vim.diagnostic.setloclist()
  end
end

local toggle_qflist = function()
  if vim.fn.getqflist({ winid = 0 }).winid ~= 0 then
    vim.cmd.cclose()
  else
    vim.cmd.copen()
  end
end

-- Neither is a prefix for anything else, so neither waits for timeoutlen.
vim.keymap.set('n', '<leader>q', toggle_qflist, { desc = 'Toggle [Q]uickfix list' })
vim.keymap.set('n', '<leader>d', toggle_loclist, { desc = 'Toggle [D]iagnostics location list' })

-- Diagnostics are quiet by default (signs and underline only -- see core.options).
-- This expands the whole buffer to full virtual lines for when you're actually
-- working through the errors in a file, rather than reading around them.
--
-- `vim.diagnostic.config` merges per key, so passing only virtual_lines leaves the
-- underline, float and severity_sort settings from core.options untouched.
--
-- `gh` shadows the built-in "start Select mode, charwise" -- Select mode being the
-- one almost nobody uses on purpose, and `v` is unaffected.
local diagnostics_expanded = false
vim.keymap.set('n', 'gh', function()
  diagnostics_expanded = not diagnostics_expanded
  vim.diagnostic.config { virtual_lines = diagnostics_expanded }
  vim.notify(
    diagnostics_expanded and 'Diagnostics: virtual lines' or 'Diagnostics: signs only',
    vim.log.levels.INFO,
    { title = 'Diagnostics' }
  )
end, { desc = 'Toggle expanded diagnostics (virtual lines)' })

vim.keymap.set('n', '<backspace>', '<cmd>nohlsearch<CR>')
vim.keymap.set('n', '<C-h>', '<C-w><C-h>', { desc = 'Move focus to the left window' })
vim.keymap.set('n', '<C-l>', '<C-w><C-l>', { desc = 'Move focus to the right window' })
vim.keymap.set('n', '<C-j>', '<C-w><C-j>', { desc = 'Move focus to the lower window' })
vim.keymap.set('n', '<C-k>', '<C-w><C-k>', { desc = 'Move focus to the upper window' })
-- Resize the current window: h/l narrower/wider, k/j taller/shorter. Pairs with
-- the <C-hjkl> navigation above: same letters, Alt instead of Ctrl. Zellij only
-- binds Alt+hjkl in its scroll mode, so they reach Neovim from the default
-- locked mode.
vim.keymap.set('n', '<M-k>', '<cmd>resize +3<CR>', { desc = 'Increase window height' })
vim.keymap.set('n', '<M-j>', '<cmd>resize -3<CR>', { desc = 'Decrease window height' })
vim.keymap.set('n', '<M-h>', '<cmd>vertical resize -5<CR>', { desc = 'Decrease window width' })
vim.keymap.set('n', '<M-l>', '<cmd>vertical resize +5<CR>', { desc = 'Increase window width' })

-- Jump straight to window N, numbered as `:h winnr()` does it: top-left first,
-- so Neotree is 1 whenever it's open.
--
-- Ctrl with a digit has no legacy terminal encoding (Ctrl-1 would just send
-- `1`), so this only works because Ghostty speaks the kitty keyboard protocol
-- and Neovim asks for "CSI u" disambiguation when the terminal advertises it.
-- In a terminal without that, these mappings are simply never triggered.
for number = 1, 9 do
  vim.keymap.set('n', '<C-' .. number .. '>', function()
    -- `{count}wincmd w` past the last window is E16, so drop the keypress
    -- rather than let it beep.
    if number <= vim.fn.winnr '$' then vim.cmd(number .. 'wincmd w') end
  end, { desc = 'Move focus to window ' .. number })
end

-- `<C-w>p` (last accessed window) rather than `<C-w>w` (cycle), so it toggles
-- back and forth instead of walking past the window you came from.
vim.keymap.set('n', '<leader>w', '<C-w>p', { desc = 'Switch to last accessed window' })
-- Neogit opens most of its buffers as tabs, and CodeDiff lives in one too, so
-- they pile up. CodeDiff cleans its session up on TabClosed, so this is safe to
-- use instead of closing the view.
vim.keymap.set('n', '<leader>o', '<cmd>tabonly<CR>', { desc = 'Close all other tabs' })
vim.keymap.set('n', '<leader>n', ':Neotree filesystem reveal left toggle<CR>', { desc = 'Toggle Neo-tree' })

vim.keymap.set('n', '<leader>f', function() require('fff').find_files() end, { desc = 'FFF find files' })
-- Resuming restores the last query but drops to normal mode: fff schedules a
-- `stopinsert` once the restored picker is up, with no option to skip it.
-- Scheduled callbacks run in order, so one queued after it gets the last word
-- and the prompt comes back ready to type, cursor at the end of the query.
local resume_live_grep = function()
  require('fff').live_grep { resume = true }
  vim.schedule(function()
    if vim.bo.filetype == 'fff_input' then vim.cmd 'startinsert!' end
  end)
end
vim.keymap.set('n', '<leader><leader>', resume_live_grep, { desc = 'FFF live grep (resumes last)' })
vim.keymap.set('n', '<tab>', function() require('telescope.builtin').buffers() end, { desc = 'Telescope buffers' })
vim.keymap.set('n', '<leader>r', function() require('telescope.builtin').resume() end, { desc = 'Telescope resume' })
vim.keymap.set('n', '<leader>t', '<cmd>Telescope telescope-tabs list_tabs<CR>', { desc = 'Telescope tabs' })

-- What is this key bound to: every active mapping, with its description and the
-- plugin bindings your config never declared. `<leader>?` because that is the
-- question it answers.
vim.keymap.set('n', '<leader>?', function() require('telescope.builtin').keymaps() end, { desc = 'Telescope keymaps' })

vim.keymap.set('n', '<leader>gg', ':Neogit<CR>', { desc = 'Open Neogit' })

vim.keymap.set('n', '<leader>m', '<cmd>RenderMarkdown toggle<CR>', { desc = 'Toggle [M]arkdown rendering' })

require('core.git_pull_request').setup()

-- CodeDiff lives in its own tabpage, so `:q` only peels off one window at a
-- time. Closing the session tears the whole tab down in one go; toggling through
-- it means the same key that opened the view also closes it. `lifecycle` is
-- codediff's internal module -- its public API has no open/close -- and the
-- version is pinned in lazy-lock.json.
local toggle_codediff = function(open_cmd)
  return function()
    local lifecycle = require 'codediff.ui.lifecycle'
    local tabpage = vim.api.nvim_get_current_tabpage()
    if lifecycle.get_session(tabpage) then
      lifecycle.close(tabpage)
    else
      vim.cmd(open_cmd)
    end
  end
end

-- Working-tree changes open in DiffBandit instead (plugins/diffbandit.lua).
local toggle_diffbandit = function()
  local diffbandit = require 'diffbandit'
  if diffbandit.is_running { panel = true } then return diffbandit.close() end

  local view, err = diffbandit.git_panel()
  if not view then vim.notify(err or 'No changes', vim.log.levels.WARN, { title = 'DiffBandit' }) end
end

-- `Gitsigns blame` opens a scroll-bound split and offers no command to close it
-- again, so closing meant `:q` from whichever side you were on. The split's buffer
-- carries filetype `gitsigns-blame`, which is enough to find it -- searching the
-- tabpage rather than tracking a window id, so the key still closes a blame split
-- that was opened before this Neovim knew about it.
local toggle_blame = function()
  for _, win in ipairs(vim.api.nvim_tabpage_list_wins(0)) do
    if vim.bo[vim.api.nvim_win_get_buf(win)].filetype == 'gitsigns-blame' then
      return vim.api.nvim_win_close(win, true)
    end
  end
  vim.cmd 'Gitsigns blame'
end

vim.keymap.set('n', '<leader>gd', toggle_diffbandit, { desc = 'Toggle git diff view' })
vim.keymap.set('n', '<leader>gh', toggle_codediff 'CodeDiff history %', { desc = 'Toggle git history for current file' })
vim.keymap.set('n', '<leader>gb', toggle_blame, { desc = 'Toggle git blame' })
vim.keymap.set('n', '<leader>gr', function() require('core.git_file_diff').pick() end, { desc = 'Diff current file between commits' })
-- The repo-wide sibling of <leader>gr, and capitalised for exactly that reason:
-- pick branches instead of commits, and get every changed file rather than just
-- this one. Reviewing a pull request locally.
vim.keymap.set('n', '<leader>gR', function() require('core.git_branch_diff').pick() end, { desc = 'Diff all files between branches' })

-- Manual format. In visual mode conform narrows to the selected range.
-- `lsp_format = 'fallback'` mirrors conform's format_on_save so the manual and
-- automatic paths use the same formatter for a given filetype.
local format_buffer = function() require('conform').format { async = true, lsp_format = 'fallback' } end

vim.keymap.set({ 'n', 'x' }, '<leader>1', format_buffer, { desc = 'Format buffer' })

-- Harpoon: a short, ordered list of files scoped to the cwd, so this project and
-- the next one keep separate lists. Unlike marks A-Z, which are one global
-- namespace shared across every project, and unlike the buffer list, which
-- core.buffer_limit prunes out from under you.
--
-- The `require` is what pulls the plugin in (no `event` on the spec), matching how
-- conform and telescope are loaded. Behaviour lives in core.harpoon; `<leader>b`
-- is a bare prefix on purpose, so none of these wait for timeoutlen.
vim.keymap.set('n', '<leader>bb', function() require('core.harpoon').toggle() end, { desc = 'Harpoon: pin/unpin file' })
vim.keymap.set('n', '<leader>bl', function() require('core.harpoon').list() end, { desc = 'Harpoon: list files' })
-- Clears immediately, with no confirmation and no undo -- the notification's count
-- is the only trace of what was there.
vim.keymap.set('n', '<leader>br', function() require('core.harpoon').clear() end, { desc = 'Harpoon: remove all' })

vim.keymap.set('n', '<leader>p', function()
  local path = vim.fn.expand '%:.'
  vim.fn.setreg('+', path)
  vim.notify(path, vim.log.levels.INFO, { title = 'Copied relative path' })
end, { desc = 'Copy relative path of current file' })

-- Sessions. persistence writes one per directory (and git branch) on exit, but
-- nothing is restored automatically -- starting nvim always gives a clean slate
-- and these keys are the way back. `<leader>s` is a bare prefix on purpose: no
-- single-key `<leader>s` mapping exists, so none of these wait for timeoutlen.
vim.keymap.set('n', '<leader>ss', function() require('persistence').load() end, { desc = 'Restore session for this directory' })
vim.keymap.set('n', '<leader>sl', function() require('persistence').load { last = true } end, { desc = 'Restore last session (any directory)' })
vim.keymap.set('n', '<leader>sp', function() require('persistence').select() end, { desc = 'Pick a session to restore' })
-- Escape hatch: after a throwaway detour (opening one unrelated file, a big
-- refactor you abandoned) this leaves the saved session as it was on disk.
vim.keymap.set('n', '<leader>sd', function() require('persistence').stop() end, { desc = "Don't save the session on exit" })
-- The quickfix list isn't part of a session -- nothing in Neovim persists one --
-- so core.quickfix_persist saves it separately, on the same directory key.
vim.keymap.set('n', '<leader>sq', function() require('core.quickfix_persist').restore() end, { desc = 'Restore saved quickfix list' })

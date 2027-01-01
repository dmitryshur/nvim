local option = vim.opt

-- line numbers
option.number = true
option.relativenumber = true

-- tabs & indentation
option.tabstop = 2 -- 2 spaces for tabs (prettier default)
option.shiftwidth = 2 -- 2 spaces for indent width
option.expandtab = true -- expand tab to spaces
option.autoindent = true -- copy indent from current line when starting new one

-- line wrapping
option.wrap = true -- enable line wrapping
-- No `colorcolumn` here: the ruler is off at startup and `:Ruler` turns it on. Its
-- width lives with that command, further down.

-- search settings
option.ignorecase = true -- ignore case when searching
option.smartcase = true -- if you include mixed case in your search, assumes you want case-sensitive

-- cursor line
option.cursorline = true -- highlight the current cursor line

-- Use full RGB colors for the active colorscheme.
option.termguicolors = true
option.background = "dark" -- colorschemes that can be light or dark will be made dark
option.signcolumn = "yes" -- show sign column so that text doesn't shift

-- backspace
option.backspace = "indent,eol,start" -- allow backspace on indent, end of line or insert mode start position

-- clipboard
option.clipboard:append("unnamedplus") -- use system clipboard as default register

-- split windows
option.splitright = true -- split vertical window to the right
option.splitbelow = true -- split horizontal window to the bottom

-- turn off swapfile
option.swapfile = false
vim.o.undofile = true
vim.opt.autoread = true

-- Neovim doesn't know Slim templates (Rails views). The filetype is enough for
-- plugins/treesitter.lua to install the parser and highlight them.
vim.filetype.add { extension = { slim = 'slim' } }

-- Keep added and removed lines distinct, with enough surrounding context to
-- understand each hunk. Histogram produces clearer source-code diffs than the
-- default Myers algorithm.
option.diffopt = 'internal,filler,closeoff,indent-heuristic,algorithm:histogram,inline:none,context:12'

-- The rows of dashes in a diff are filler lines: where one pane has content the
-- other doesn't, vim pads the shorter side to keep them aligned and fills those
-- rows with `fillchars` `diff`, which defaults to '-'. A blank leaves the gap
-- visible through its background alone without drawing anything that reads like
-- text. CodeDiff draws its own filler rows and gets the same blank through its
-- `filler_text`. `:append` rather than assignment so the rest of fillchars keeps
-- Neovim's defaults.
vim.opt.fillchars:append { diff = ' ' }

-- Highlight when yanking (copying) text
-- `:Ruler` shows or hides the column ruler. A command rather than a keymap because
-- it gets used rarely enough not to be worth a key, and nothing sets `colorcolumn`
-- at startup, so it begins hidden -- '' is Neovim's own default for the option.
--
-- The width is a constant rather than being read back off the option, precisely
-- because the option starts empty: there would be nothing to read.
--
-- `colorcolumn` is window-local, so setting only the current window would leave
-- splits disagreeing about whether the ruler is showing. The global default is set
-- too, otherwise windows opened after a toggle come back with the old state.
local RULER_WIDTH = '100'

vim.api.nvim_create_user_command('Ruler', function()
  local value = vim.wo.colorcolumn ~= '' and '' or RULER_WIDTH

  vim.go.colorcolumn = value
  for _, win in ipairs(vim.api.nvim_list_wins()) do
    vim.wo[win].colorcolumn = value
  end
end, { desc = 'Toggle the column ruler' })

vim.api.nvim_create_autocmd('TextYankPost', {
  desc = 'Highlight when yanking (copying) text',
  group = vim.api.nvim_create_augroup('kickstart-highlight-yank', { clear = true }),
  callback = function() vim.hl.on_yank() end,
})

local file_signatures = {}

local function file_signature(bufnr)
  local name = vim.api.nvim_buf_get_name(bufnr)
  if name == '' or name:find '://' then return end
  local stat = vim.uv.fs_stat(name)
  if not stat then return end

  return table.concat({
    stat.dev,
    stat.ino,
    stat.size,
    stat.mtime.sec,
    stat.mtime.nsec,
    stat.ctime.sec,
    stat.ctime.nsec,
  }, ':')
end

local function remember_file(bufnr)
  file_signatures[bufnr] = file_signature(bufnr)
end

local function check_external_file_changes()
  if vim.g.SessionLoad == 1 then return end

  local diagnostic_clients = {}

  for _, bufnr in ipairs(vim.api.nvim_list_bufs()) do
    if vim.api.nvim_buf_is_loaded(bufnr) and vim.bo[bufnr].buftype == '' then
      local current = file_signature(bufnr)
      local previous = file_signatures[bufnr]

      if current and previous and current ~= previous and not vim.bo[bufnr].modified then
        for _, client in ipairs(vim.lsp.get_clients { bufnr = bufnr, method = 'textDocument/diagnostic' }) do
          diagnostic_clients[client.id] = true
        end
        file_signatures[bufnr] = current
        vim.api.nvim_buf_call(bufnr, function() vim.cmd 'silent! edit!' end)
        remember_file(bufnr)
      elseif not previous then
        file_signatures[bufnr] = current
      end
    end
  end

  vim.cmd 'checktime'

  -- Reloading refreshes the changed document, but not diagnostics in files that depend on it.
  local refresh_diagnostics = vim.lsp.handlers['workspace/diagnostic/refresh']
  if refresh_diagnostics then
    for client_id in pairs(diagnostic_clients) do
      refresh_diagnostics(nil, nil, { client_id = client_id })
    end
  end
end

vim.api.nvim_create_autocmd({ 'BufReadPost', 'BufWritePost', 'BufFilePost' }, {
  desc = 'Remember file state for external change detection',
  group = vim.api.nvim_create_augroup('remember-file-state', { clear = true }),
  callback = function(event) remember_file(event.buf) end,
})

vim.api.nvim_create_autocmd({ 'BufDelete', 'BufWipeout' }, {
  desc = 'Forget file state for deleted buffers',
  group = vim.api.nvim_create_augroup('forget-file-state', { clear = true }),
  callback = function(event) file_signatures[event.buf] = nil end,
})

vim.api.nvim_create_autocmd({ 'FocusGained', 'BufEnter', 'CursorHold', 'TermClose' }, {
  desc = 'Check for externally changed files',
  group = vim.api.nvim_create_augroup('check-external-file-changes', { clear = true }),
  callback = check_external_file_changes,
})

-- Focus and CursorHold events are not guaranteed while another process edits a
-- file beside a focused Neovim. Include inode and ctime because Git can restore
-- a same-sized file without producing an mtime change that :checktime notices.
vim.fn.timer_start(1000, check_external_file_changes, { ['repeat'] = -1 })

vim.diagnostic.config {
  update_in_insert = false,
  severity_sort = true,
  float = { border = 'rounded', source = 'if_many' },
  underline = { severity = { min = vim.diagnostic.severity.WARN } },

  -- Nothing is drawn into the buffer: diagnostics show up as a sign in the
  -- signcolumn and an underline on the code, and the message itself only when
  -- asked for -- `]d`/`[d` (which opens the float below) or `<leader>3`, which
  -- toggles full virtual lines on for as long as you're working through a file.
  virtual_text = false,
  virtual_lines = false,

  -- `jump.float = true` is the older spelling of this and is deprecated for
  -- removal in 0.14; on_jump is the replacement. Same behaviour: scope = cursor
  -- and focus = false are what the compatibility shim passed. The border and
  -- source settings come from the `float` config above, which open_float reads.
  jump = {
    on_jump = function(_, bufnr)
      vim.diagnostic.open_float { bufnr = bufnr, scope = 'cursor', focus = false }
    end,
  },
}

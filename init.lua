local lazypath = vim.fn.stdpath 'data' .. '/lazy/lazy.nvim'
if not (vim.uv or vim.loop).fs_stat(lazypath) then
  local lazyrepo = 'https://github.com/folke/lazy.nvim.git'
  local out = vim.fn.system { 'git', 'clone', '--filter=blob:none', '--branch=stable', lazyrepo, lazypath }
  if vim.v.shell_error ~= 0 then
    error('Error cloning lazy.nvim:\n' .. out)
  end
end

local rtp = vim.opt.rtp
rtp:prepend(lazypath)

-- Before lazy.setup so lualine, which loads at startup, reads this theme's
-- colours when it sets itself up.
vim.cmd.colorscheme 'jetbrains'

require('lazy').setup {
  require 'plugins.sonokai',
  require 'plugins.neotree',
  require 'plugins.lualine',
  require 'plugins.treesitter',
  require 'plugins.telescope',
  require 'plugins.fff',
  require 'plugins.lsp',
  require 'plugins.blink',
  require 'plugins.codediff',
  require 'plugins.diffbandit',
  require 'plugins.neogit',
  require 'plugins.gitsigns',
  require 'plugins.conform',
  require 'plugins.persistence',
  require 'plugins.harpoon',
  require 'plugins.render_markdown',
}

require 'core.options'
require 'core.keymaps'
require 'core.buffer_limit'
require 'core.mark_signs'
require 'core.quickfix_persist'

-- Renders Markdown inside the buffer: styled headings, code blocks on a
-- background, markup characters hidden. The cursor line and Insert mode show
-- the raw text, so editing still works. <leader>m (core/keymaps.lua) toggles it
-- everywhere; it covers the Godot docs pages too (core/godot_docs.lua).
return {
  'MeanderingProgrammer/render-markdown.nvim',
  dependencies = { 'nvim-treesitter/nvim-treesitter', 'nvim-tree/nvim-web-devicons' },
  ft = 'markdown',
  -- So <leader>m works before a Markdown buffer has loaded the plugin.
  cmd = 'RenderMarkdown',
  opts = {},
}

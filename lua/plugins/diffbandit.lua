-- JetBrains-style diff viewer on trial for <leader>gd (core/keymaps.lua): each side
-- keeps its own shape and line numbers, and a gutter between them connects the
-- changes. File history and the commit / branch pickers still open in CodeDiff.
return {
  'CoreyKaylor/diffbandit.nvim',
  cmd = 'DiffBandit',
  -- Local fixes for `:DiffBandit pr`, one patch each:
  --   * async-pr-details: the details of the PR under the cursor came from a blocking
  --     `gh` call, so every j / k froze for the length of a GitHub request.
  --   * edit-pr-drafts: `e` edits an unsent comment in the K and T windows.
  -- Lazy won't update a plugin with local changes: to update, run `git checkout .` in
  -- its folder first, and delete a patch once upstream covers it.
  build = 'git apply ' .. vim.fn.shellescape(vim.fn.stdpath 'config' .. '/patches') .. '/diffbandit-*.patch',
  opts = {
    -- Its own stage key goes through a command it has deprecated.
    deprecation_warnings = false,
    navigation = {
      -- The gitsigns hunk keys. DiffBandit takes a single key per action, so
      -- ]c / [c do nothing here.
      hunk_keys = { next = ']h', prev = '[h' },
      -- These would shadow the ]d / [d diagnostic jumps in the file being edited.
      document_keys = { top = false, bottom = false },
    },
    -- Both stage keys default to <Space>, mapped with `nowait`: every <leader>
    -- mapping would stage something instead. `hs` is the gitsigns key.
    actions = { keys = { toggle_stage = 'hs' } },
    git = {
      panel = {
        view = 'tree',
        keys = {
          toggle_stage = 's',
          scroll_diff_down = '<C-f>',
          scroll_diff_up = '<C-b>',
        },
      },
    },
    ui = {
      -- The same 12 lines around each hunk as CodeDiff.
      fold = { enabled = true, context = 12 },
      -- By default a DiffAdd / DiffDelete background this close to Normal is
      -- replaced with a built-in one; 0 keeps the colorscheme's.
      theme = { min_background_delta = 0 },
    },
  },
}

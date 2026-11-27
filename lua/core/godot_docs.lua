-- Godot's class reference, read inside Neovim.
--
-- Godot's language server answers textDocument/definition only with places in
-- .gd files, so `gd` on anything built into the engine (Input, Sprite2D,
-- is_action_pressed, ...) finds nothing. The server does know those symbols:
-- textDocument/declaration on one makes it send a `gdscript/show_native_symbol`
-- notification carrying the symbol and its docs, and its custom
-- textDocument/nativeSymbol request does the same for a whole class, members
-- included. This module renders those as one read-only Markdown page per class,
-- opened in the current window like any other jump (<C-o> goes back), with the
-- cursor on the member that was asked about.
--
-- Every page arrives through on_native_symbol(): asking for a class with
-- nativeSymbol triggers the same notification, so `gd` in a script and `gd` on
-- a name inside a page take the same path.

local M = {}

local CLASS = 5 -- LSP SymbolKind.Class

-- Member sections in the order Godot's own docs page uses, by LSP SymbolKind.
local SECTIONS = {
  { title = 'Properties', kinds = { [7] = true, [8] = true, [13] = true } },
  { title = 'Constructors', kinds = { [9] = true } },
  { title = 'Methods', kinds = { [6] = true, [12] = true } },
  { title = 'Operators', kinds = { [25] = true } },
  { title = 'Signals', kinds = { [24] = true } },
  { title = 'Enumerations', kinds = { [10] = true } },
  { title = 'Constants', kinds = { [14] = true, [22] = true } },
}

-- Rendered pages by class name: { buf = bufnr, anchors = { [member] = line } }.
local pages = {}

-- The member to put the cursor on when the requested class page arrives.
local pending_member

-- Inline BBCode -> Markdown, following Godot's own marked_documentation()
-- (modules/gdscript/language_server/godot_lsp.h), which is what K shows.
local LINK_TAGS = {
  class = true,
  method = true,
  member = true,
  signal = true,
  enum = true,
  constant = true,
  param = true,
  annotation = true,
  theme_item = true,
  operator = true,
  constructor = true,
}
local INLINE_TAGS = { code = '`', kbd = '`', b = '**', i = '*', s = '~~', u = '', center = '' }

local function inline(line)
  -- [lb] and [rb] are literal brackets; park them so the tag rules skip them.
  line = line:gsub('%[lb%]', '\1'):gsub('%[rb%]', '\2'):gsub('%[br%]', '\n\n')
  -- Text inside [code] is literal, so the [int] in `Array[int]` is not a link.
  -- Tags can carry attributes: [code skip-lint].
  local spans = {}
  line = line:gsub('%[code[^%]]*%](.-)%[/code%]', function(text)
    table.insert(spans, text)
    return '\3' .. #spans .. '\4'
  end)
  for tag, md in pairs(INLINE_TAGS) do
    line = line:gsub('%[/?' .. tag .. '%f[ %]][^%]]*%]', md)
  end
  line = line:gsub('%[/?font[^%]]*%]', ''):gsub('%[/?color[^%]]*%]', ''):gsub('%[img[^%]]*%].-%[/img%]', '')
  line = line:gsub('%[(%a[%w_]*) ([^%]]+)%]', function(tag, name)
    if LINK_TAGS[tag] then
      return '`' .. name .. '`'
    end
  end)
  -- A bare [Name] is a link to a class.
  line = line:gsub('%[([^%s%[%]=/]+)%]', function(name)
    if name ~= 'url' then
      return '`' .. name .. '`'
    end
  end)
  line = line:gsub('%[url=([^%]]+)%](.-)%[/url%]', '[%2](%1)'):gsub('%[url%](.-)%[/url%]', '[%1](%1)')
  line = line:gsub('\3(%d+)\4', function(i)
    return '`' .. spans[tonumber(i)] .. '`'
  end)
  return (line:gsub('\1', '['):gsub('\2', ']'))
end

-- A docs string -> Markdown lines. [codeblocks] holds the same example in
-- several languages; only its [gdscript] part is kept, as Godot does.
local function to_markdown(bbcode)
  local out = {}
  local in_listing, in_codeblocks = false, false
  for _, line in ipairs(vim.split(vim.trim(bbcode), '\n')) do
    if line:find('[codeblocks]', 1, true) then
      in_codeblocks = true
    elseif line:find('[/codeblocks]', 1, true) then
      in_codeblocks = false
    elseif in_codeblocks and line:find '%[gdscript[ %]]' then -- also [gdscript skip-lint]
      in_listing = true
      table.insert(out, '```gdscript')
    elseif in_codeblocks and line:find('[/gdscript]', 1, true) then
      in_listing = false
      table.insert(out, '```')
    elseif in_codeblocks and not in_listing then
      -- Another language's version of the example.
    elseif line:find('[/codeblock]', 1, true) then
      in_listing = false
      table.insert(out, '```')
    elseif line:find('[codeblock', 1, true) then
      in_listing = true
      table.insert(out, '```' .. (line:match 'lang=([%w_]+)' or 'gdscript'))
    elseif in_listing then
      table.insert(out, line)
    else
      vim.list_extend(out, vim.split(inline(vim.trim(line)), '\n'))
    end
  end
  return out
end

local function render(class)
  local lines, anchors = {}, {}
  local function add(...)
    vim.list_extend(lines, { ... })
  end
  local function add_docs(docs)
    if docs and docs ~= '' then
      vim.list_extend(lines, to_markdown(docs))
      add ''
    end
  end

  add('# ' .. class.name, '')
  local parent = (class.detail or ''):match 'extends (%S+)'
  if parent then
    add('Inherits: `' .. parent .. '`', '')
  end
  add_docs(class.documentation)

  local members = class.children or {}
  local other = { title = 'Other', kinds = {} }
  for _, member in ipairs(members) do
    local known = vim.iter(SECTIONS):any(function(section)
      return section.kinds[member.kind]
    end)
    if not known then
      other.kinds[member.kind] = true
    end
  end

  for _, section in ipairs(vim.list_extend(vim.list_slice(SECTIONS), { other })) do
    local in_section = vim.tbl_filter(function(member)
      return section.kinds[member.kind]
    end, members)
    if #in_section > 0 then
      add('## ' .. section.title, '')
      for _, member in ipairs(in_section) do
        anchors[member.name] = anchors[member.name] or #lines + 1
        -- "func Input.is_action_pressed(...)" reads as "func is_action_pressed(...)" on Input's page.
        local signature = (member.detail or member.name):gsub(' ' .. vim.pesc(class.name) .. '%.', ' ', 1)
        add('### ' .. member.name, '', '```gdscript', signature, '```', '')
        if member.deprecated then
          add('**Deprecated.**', '')
        end
        add_docs(member.documentation)
      end
    end
  end
  return lines, anchors
end

local function gdscript_client()
  local client = vim.lsp.get_clients({ name = 'gdscript' })[1]
  if not client then
    vim.notify('Godot is not connected. Is the Godot editor open?', vim.log.levels.WARN)
  end
  return client
end

-- The page for `class`, unless it was never made or :bdelete unloaded it,
-- which empties a scratch buffer.
local function loaded_page(class)
  local page = pages[class]
  if page and vim.api.nvim_buf_is_loaded(page.buf) then
    return page
  end
end

-- Opens the page for `class`, fetching it from Godot the first time.
local function open(class, member)
  if loaded_page(class) then
    return M.show(class, member)
  end

  local client = gdscript_client()
  if not client then
    return
  end
  pending_member = member
  client:request('textDocument/nativeSymbol', { native_class = class, symbol_name = class }, function(_, result)
    -- A class comes back through on_native_symbol(); nothing means no such class.
    if not result then
      pending_member = nil
      vim.notify('No Godot docs for ' .. class, vim.log.levels.INFO)
    end
  end)
end

-- `gd` inside a page: follows `Class`, `Class.member`, or a member of this page.
local function follow()
  local line = vim.api.nvim_get_current_line()
  local col = vim.api.nvim_win_get_cursor(0)[2] + 1
  local first, last = col, col - 1
  while first > 1 and line:sub(first - 1, first - 1):match '[%w_.@]' do
    first = first - 1
  end
  while last < #line and line:sub(last + 1, last + 1):match '[%w_.@]' do
    last = last + 1
  end
  local name = line:sub(first, last):gsub('^%.+', ''):gsub('%.+$', '')
  if name == '' then
    return
  end

  local class, member = name:match '^(.+)%.([^.]+)$'
  if not class then
    local here = vim.b.godot_docs_class
    if pages[here] and pages[here].anchors[name] then
      class, member = here, name
    else
      class = name
    end
  end
  open(class, member)
end

local function create_page(class)
  local lines, anchors = render(class)
  -- An unloaded page still holds its name.
  local stale = pages[class.name]
  if stale and vim.api.nvim_buf_is_valid(stale.buf) then
    vim.api.nvim_buf_delete(stale.buf, { force = true })
  end
  -- Listed, so the <tab> buffers picker finds it; scratch: nofile, kept when hidden.
  local buf = vim.api.nvim_create_buf(true, true)
  vim.api.nvim_buf_set_name(buf, 'godot-docs://' .. class.name)
  vim.api.nvim_buf_set_lines(buf, 0, -1, false, lines)
  vim.bo[buf].modifiable = false
  vim.b[buf].godot_docs_class = class.name
  vim.bo[buf].filetype = 'markdown'
  vim.keymap.set('n', 'gd', follow, { buffer = buf, desc = 'Godot docs: follow the name under the cursor' })
  -- On every display, not just from `gd`: the buffers picker shows pages too.
  vim.api.nvim_create_autocmd('BufWinEnter', {
    buffer = buf,
    callback = function()
      for option, value in pairs { wrap = true, linebreak = true, conceallevel = 2 } do
        vim.api.nvim_set_option_value(option, value, { scope = 'local', win = 0 })
      end
    end,
  })
  pages[class.name] = { buf = buf, anchors = anchors }
end

-- Shows a rendered page in the current window.
function M.show(class, member)
  local page = pages[class]
  local win = vim.api.nvim_get_current_win()
  vim.cmd "normal! m'" -- so <C-o> returns to where you were
  vim.api.nvim_win_set_buf(win, page.buf)
  vim.api.nvim_win_set_cursor(win, { page.anchors[member] or 1, 0 })
  vim.cmd 'normal! zt'
end

-- Handler for Godot's `gdscript/show_native_symbol` notification.
function M.on_native_symbol(_, symbol)
  if symbol.kind == CLASS then
    if not loaded_page(symbol.name) then
      create_page(symbol)
    end
    local member = pending_member
    pending_member = nil
    M.show(symbol.name, member)
  else
    open(symbol.native_class, symbol.name)
  end
end

-- `gd` in a GDScript buffer: jump to the definition, or, for something built
-- into the engine, open its docs page. Godot sends that page as a
-- notification while answering the declaration request, which then comes back
-- empty.
function M.goto_definition()
  local client = gdscript_client()
  if not client then
    return
  end
  local params = vim.lsp.util.make_position_params(0, client.offset_encoding)
  client:request('textDocument/declaration', params, function(_, result)
    if result and not vim.tbl_isempty(result) then
      require('telescope.builtin').lsp_definitions()
    end
  end, 0)
end

return M

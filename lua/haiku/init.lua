local M = {}

M.haikus_winnr = nil
M.haikus_panel = nil
M.saved_context = {}
M.source_winnr = nil

M.setup = function(opts)
  opts = opts or {}

  M.haikus_path = opts.haikus_path or vim.fn.expand '~/.local/share/nvim/haiku/haikus.md'
  M.create_haikus_file()

  M.daily_headers = opts.daily_headers
  if M.daily_headers == nil then
    M.daily_headers = true
  end

  M.capture_context = opts.capture_context
  if M.capture_context == nil then
    M.capture_context = true
  end

  M.keymaps = vim.tbl_deep_extend('force', {
    toggle_add_haiku = '<Leader>h',
    toggle_add_haiku_ctx_invert = '<Leader>ih',
    toggle_haikus = '<Leader>H',
    get_visual_selection = '<Leader>g',
    append_haiku = '<Leader>ah',
  }, opts.keymaps or {})

  M.ui_opts = vim.tbl_deep_extend('force', {
    border = 'rounded',
    winblend = 0,
    win_width = 0.3,
    win_height = 3,
    panel_width = 0.33,
    panel_border = 'none',
  }, opts.ui or {})

  M.date_format = opts.date_format or '%d-%m-%Y'
  M.notify = opts.notify ~= false -- default true

  vim.api.nvim_create_user_command('Haiku', function()
    M.toggle_add_haiku()
  end, {})

  vim.api.nvim_set_keymap(
    'n',
    M.keymaps.toggle_add_haiku,
    ':lua require("haiku").toggle_add_haiku("n")<CR>',
    { noremap = true, silent = true }
  )

  vim.api.nvim_set_keymap(
    'n',
    M.keymaps.toggle_add_haiku_ctx_invert,
    ':lua require("haiku").toggle_add_haiku("n", true)<CR>',
    { noremap = true, silent = true }
  )

  vim.api.nvim_set_keymap(
    'v',
    M.keymaps.toggle_add_haiku,
    ':lua require("haiku").toggle_add_haiku("v")<CR>',
    { noremap = true, silent = true }
  )

  vim.api.nvim_set_keymap(
    'v',
    M.keymaps.toggle_add_haiku_ctx_invert,
    ':lua require("haiku").toggle_add_haiku("v", true)<CR>',
    { noremap = true, silent = true }
  )

  vim.api.nvim_set_keymap(
    'n',
    M.keymaps.append_haiku,
    ':lua require("haiku").toggle_add_haiku("n", false, true)<CR>',
    { noremap = true, silent = true }
  )

  vim.api.nvim_set_keymap(
    'v',
    M.keymaps.append_haiku,
    ':lua require("haiku").toggle_add_haiku("v", false, true)<CR>',
    { noremap = true, silent = true }
  )

  vim.api.nvim_set_keymap(
    'n',
    M.keymaps.toggle_haikus,
    ':lua require("haiku").toggle_haikus()<CR>',
    { noremap = true, silent = true }
  )

  vim.api.nvim_set_keymap(
    'v',
    M.keymaps.get_visual_selection,
    ':lua require("haiku").get_visual_selection()<CR>',
    { noremap = true, silent = true }
  )
end

M.get_date_header = function()
  local todays_date = os.date(M.date_format)
  return '## ' .. todays_date
end

M.create_haikus_file = function()
  if vim.fn.filereadable(M.haikus_path) ~= 1 then
    local dir_path = vim.fn.fnamemodify(M.haikus_path, ':h')
    vim.fn.mkdir(dir_path, 'p')
    local file = io.open(M.haikus_path, 'w')
    if file then
      file:write '# Haikus\n\n'
      file:close()
    end
  end
end

M.find_header_line = function(lines, header)
  for i = #lines, 1, -1 do
    local line = lines[i]
    if line == header then
      return i
    end
  end
  return nil
end

M.get_insertion_point = function(lines, header_line)
  if header_line == nil then
    return 1
  end

  return header_line + 1
end

M.find_append_point = function(lines, start, skip_blank)
  local first = start
  if skip_blank then
    while first <= #lines and not lines[first]:match '%S' do
      first = first + 1
    end
  end
  if first > #lines or not lines[first]:match '%S' or lines[first]:match '^#' then
    return nil
  end

  local last = first
  while last < #lines and lines[last + 1]:match '%S' and not lines[last + 1]:match '^#' do
    last = last + 1
  end

  if last > first and lines[last]:match '^`→' then
    return last - 1
  end
  return last
end

M.get_context = function()
  local bufname = vim.api.nvim_buf_get_name(0)
  if bufname == M.haikus_path or vim.bo.buftype == 'terminal' then
    return nil
  end

  return { vim.api.nvim_buf_get_name(0), vim.fn.line '.' }
end

M.parse_reference = function(line_text)
  local path, line = line_text:match '`→%s*(.+):(%d+)`'
  return { path, tonumber(line) }
end

M.jump_to_reference = function()
  local row = vim.api.nvim_win_get_cursor(0)[1]
  local lines = vim.api.nvim_buf_get_lines(0, 0, -1, false)

  for i = row, #lines do
    local line = lines[i]
    if line:match '^%s*$' then
      break
    end
    if line:match '→' then
      local ref = M.parse_reference(line)
      if ref[1] and ref[2] and M.source_winnr and vim.api.nvim_win_is_valid(M.source_winnr) then
        local bufnr = vim.fn.bufadd(ref[1])
        vim.fn.bufload(bufnr)
        vim.api.nvim_win_set_buf(M.source_winnr, bufnr)
        vim.api.nvim_win_set_cursor(M.source_winnr, { ref[2], 0 })
        vim.api.nvim_set_current_win(M.source_winnr)
      end
      return
    end
  end
end

M.setup_buffer_options = function(bufnr)
  vim.api.nvim_buf_set_option(bufnr, 'filetype', 'markdown')
  vim.api.nvim_buf_set_option(bufnr, 'buftype', 'nofile')
  vim.api.nvim_buf_set_option(bufnr, 'bufhidden', 'wipe')
  vim.api.nvim_buf_set_option(bufnr, 'modified', false)

  vim.api.nvim_create_autocmd('BufWinLeave', {
    buffer = bufnr,
    callback = function()
      if M.haikus_winnr then
        M.haikus_winnr = nil
      end
    end,
  })

  vim.api.nvim_create_autocmd('QuitPre', {
    buffer = bufnr,
    callback = function()
      M.save_and_close()
      return true
    end,
  })
end

M.write_haiku = function(lines, bufnr, visual_save, append)
  local has_content = false
  for _, line in ipairs(lines) do
    if line:match '%S' then
      has_content = true
      break
    end
  end

  if has_content then
    if #lines > 0 then
      local haikus_bufnr = M.get_haikus_buffer()
      vim.o.autoread = true
      vim.cmd('silent! checktime ' .. haikus_bufnr)

      local haikus_lines = vim.api.nvim_buf_get_lines(haikus_bufnr, 0, -1, false)
      local today_header = M.get_date_header()
      local header_idx = M.daily_headers and M.find_header_line(haikus_lines, today_header) or nil

      local append_idx
      if append then
        local block_start = header_idx and header_idx + 1 or 2
        append_idx = M.find_append_point(haikus_lines, block_start, header_idx == nil)
      end

      local new_content = {}

      for _, line in ipairs(lines) do
        table.insert(new_content, line)
      end

      if append_idx == nil then
        if M.saved_context ~= nil then
          table.insert(new_content, '`→ ' .. M.saved_context[1] .. ':' .. M.saved_context[2] .. '`')
        end
        table.insert(new_content, '')
      end

      if append_idx ~= nil then
        vim.api.nvim_buf_set_lines(haikus_bufnr, append_idx, append_idx, false, new_content)
      elseif not M.daily_headers then
        vim.api.nvim_buf_set_lines(haikus_bufnr, 1, 1, false, new_content)
      else
        local insertion_point = M.get_insertion_point(haikus_lines, header_idx)

        if header_idx == nil then
          table.insert(new_content, 1, today_header)
        end

        vim.api.nvim_buf_set_lines(haikus_bufnr, insertion_point - 1, insertion_point - 1, false, new_content)
      end

      vim.api.nvim_buf_call(haikus_bufnr, function()
        vim.cmd 'silent write'
      end)

      if M.notify then
        vim.notify('Haiku saved', vim.log.levels.INFO)
      end
    end
  end
  if not visual_save and bufnr ~= nil then
    vim.api.nvim_buf_set_option(bufnr, 'modified', false)
    vim.api.nvim_win_close(M.haikus_winnr, true)
    M.haikus_winnr = nil
  end
end

M.save_and_close = function(append)
  if M.haikus_winnr and vim.api.nvim_win_is_valid(M.haikus_winnr) then
    local bufnr = vim.api.nvim_win_get_buf(M.haikus_winnr)
    local lines = vim.api.nvim_buf_get_lines(bufnr, 0, -1, false)

    M.write_haiku(lines, bufnr, false, append)
  end
end

M.discard_and_close = function()
  if M.haikus_winnr and vim.api.nvim_win_is_valid(M.haikus_winnr) then
    local bufnr = vim.api.nvim_win_get_buf(M.haikus_winnr)
    vim.api.nvim_buf_set_option(bufnr, 'modified', false)
    vim.api.nvim_win_close(M.haikus_winnr, true)
    M.haikus_winnr = nil
    if M.notify then
      vim.notify('Note discarded', vim.log.levels.INFO, { title = 'Haiku' })
    end
  end
end

M.get_visual_selection = function()
  local start_pos = vim.fn.getpos "'<"
  local end_pos = vim.fn.getpos "'>"
  local lines = vim.api.nvim_buf_get_lines(0, start_pos[2] - 1, end_pos[2], false)
  lines[#lines] = lines[#lines]:sub(1, end_pos[3])
  lines[1] = lines[1]:sub(start_pos[3])
  return lines
end

M.save_visual_selection = function(append)
  local lines = M.get_visual_selection()
  M.write_haiku(lines, nil, true, append)
end

M.create_floating_window = function(append)
  local width = math.floor(vim.o.columns * M.ui_opts.win_width)
  local height = M.ui_opts.win_height

  local col = math.floor((vim.o.columns - width) / 2)
  local row = math.floor((vim.o.lines - height) / 2)

  local opts = {
    relative = 'editor',
    width = width,
    height = height,
    col = col,
    row = row,
    style = 'minimal',
    border = M.ui_opts.border,
    title = 'Haiku',
    title_pos = 'center',
  }

  local buffer = vim.api.nvim_create_buf(false, true)
  M.setup_buffer_options(buffer)

  if append == nil then
    vim.api.nvim_buf_set_keymap(
      buffer,
      'n',
      '<CR>',
      '<cmd>lua require("haiku").save_and_close()<CR>',
      { noremap = true, desc = 'Save note and close window' }
    )

    vim.api.nvim_buf_set_keymap(
      buffer,
      'n',
      '<Esc>',
      '<cmd>lua require("haiku").save_and_close()<CR>',
      { noremap = true, silent = true, desc = 'Save note and close' }
    )
  else
    vim.api.nvim_buf_set_keymap(
      buffer,
      'n',
      '<CR>',
      '<cmd>lua require("haiku").save_and_close(true)<CR>',
      { noremap = true, desc = 'Append note and close window' }
    )
    vim.api.nvim_buf_set_keymap(
      buffer,
      'n',
      '<Esc>',
      '<cmd>lua require("haiku").save_and_close(true)<CR>',
      { noremap = true, silent = true, desc = 'Save note and close' }
    )
  end
  vim.api.nvim_buf_set_keymap(
    buffer,
    'i',
    '<C-c>',
    '<cmd>lua require("haiku").discard_and_close()<CR>',
    { noremap = true, silent = true, desc = 'Discard note and close' }
  )

  local winnr = vim.api.nvim_open_win(buffer, true, opts)
  vim.cmd 'startinsert'
  vim.api.nvim_win_set_option(winnr, 'winblend', M.ui_opts.winblend)
  vim.api.nvim_win_set_option(winnr, 'cursorline', true)

  return winnr
end

M.get_haikus_buffer = function()
  local haikus_bufnr = vim.fn.bufnr(M.haikus_path)
  if haikus_bufnr == -1 then
    haikus_bufnr = vim.fn.bufadd(M.haikus_path)
    vim.bo[haikus_bufnr].swapfile = false
    vim.fn.bufload(haikus_bufnr)
  end

  return haikus_bufnr
end

M.create_floating_panel = function()
  local win_width = vim.api.nvim_win_get_width(0)
  local win_height = vim.api.nvim_win_get_height(0)
  local width = math.floor(win_width * M.ui_opts.panel_width)
  local col = win_width - width
  local row = 0

  local opts = {
    relative = 'win',
    win = 0,
    width = width,
    height = win_height,
    col = col,
    row = row,
    anchor = 'NW',
    style = 'minimal',
    border = M.ui_opts.panel_border,
  }

  local bufnr = M.get_haikus_buffer()

  vim.api.nvim_buf_set_option(bufnr, 'filetype', 'markdown')
  vim.api.nvim_buf_set_option(bufnr, 'bufhidden', 'hide')
  vim.api.nvim_buf_set_option(bufnr, 'buftype', '')
  vim.api.nvim_buf_set_option(bufnr, 'modified', false)

  local winnr = vim.api.nvim_open_win(bufnr, true, opts)

  vim.api.nvim_win_set_option(winnr, 'winhl', 'Normal:PanelNormal')

  vim.keymap.set('n', 'gr', M.jump_to_reference, { buffer = bufnr })

  return winnr
end

M.toggle_add_haiku = function(mode, ctx_invert, append)
  local capture = M.capture_context ~= (ctx_invert == true)
  if mode == 'v' or mode == 'V' or mode == '\22' then
    M.saved_context = capture and M.get_context() or nil
    M.save_visual_selection(append)
  else
    if M.haikus_winnr and vim.api.nvim_win_is_valid(M.haikus_winnr) then
      vim.api.nvim_win_close(M.haikus_winnr, true)
      M.haikus_winnr = nil
    else
      M.saved_context = capture and M.get_context() or nil
      M.haikus_winnr = M.create_floating_window(append)
    end
  end
end

M.toggle_haikus = function()
  if M.haikus_panel and vim.api.nvim_win_is_valid(M.haikus_panel) then
    vim.api.nvim_win_close(M.haikus_panel, true)
    M.haikus_panel = nil
    M.source_winnr = nil
  else
    M.source_winnr = vim.api.nvim_get_current_win()
    M.haikus_panel = M.create_floating_panel()
  end
end

return M

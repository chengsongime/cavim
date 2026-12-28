" Two paths of saving and renaming that no other
" test takes:
"   - [autoarg] autoarg_on_save: :write completes a Verilog-1995 port list
"     (willSaveWaitUntil), the file compiles, a second :write changes nothing;
"     without the option :write leaves the list alone;
"   - lazyverilog/renameUnresolved: the handler registered with the server
"     lists the locations in a preview and says how many (the v2.3.2 server
"     does not send it; the client is ready when one does).
execute 'source' fnameescape(expand('<sfile>:p:h') . '/lib.vim')
set nomore

let s:header = 'module legacy_alu\s*(\_s*clk,\_s*a,\_s*b,\_s*op,\_s*y\_s*);'
function! s:compiles(dir) abort
  if !executable('iverilog')
    return -1
  endif
  call system('cd ' . shellescape(a:dir) . ' && iverilog -g2012 -o /dev/null legacy_alu.v')
  return v:shell_error == 0
endfunction

" ---- on: the port list is completed when saving --------------------------------------
let s:dir = TCopyFixture('autoarg_save')
let s:orig = readfile(s:dir . '/legacy_alu.v')
call TEqual(s:orig[1], 'module legacy_alu (clk, a, b);', 'before: op and y are missing from the port list')
execute 'edit' s:dir . '/legacy_alu.v'
call TTrue(TWaitForServer(), 'server ready')
call cavim#lsp#wait_parsed(bufnr('%'))
silent write
let s:disk = readfile(s:dir . '/legacy_alu.v')
call TMatch(join(s:disk, "\n"), s:header, 'on save: op and y added to the port list')
call TEqual(getline(1, '$'), s:disk, 'buffer and file agree')
call TFalse(&modified, 'saved, not modified')
let s:close = match(s:disk, ');\s*$')
call TEqual(s:disk[0], s:orig[0], 'comment line kept')
call TEqual(s:disk[s:close + 1 :], s:orig[2:], 'only the port list changed')
if executable('iverilog')
  call TEqual(s:compiles(s:dir), 1, 'after: compiles')
else
  call TNote('compile check SKIPPED (no iverilog)')
endif
call cavim#lsp#wait_parsed(bufnr('%'))
silent write
call TEqual(readfile(s:dir . '/legacy_alu.v'), s:disk, 'second save: nothing more to add')

" ---- off: :write leaves the port list alone ---------------------------------------------
let s:dir2 = TCopyFixture('autoarg_nosave')
execute 'edit' s:dir2 . '/legacy_alu.v'
call cavim#lsp#wait_parsed(bufnr('%'))
call setline(1, '// The port list misses op and y; autoarg_on_save is off.')
silent write
let s:disk2 = readfile(s:dir2 . '/legacy_alu.v')
call TEqual(s:disk2[1], 'module legacy_alu (clk, a, b);', 'off: port list unchanged')
call TEqual(s:disk2[0], '// The port list misses op and y; autoarg_on_save is off.', 'off: the edit itself saved')

" ---- renameUnresolved --------------------------------------------------------------------
let s:srv = cavim#lsp#server()
let s:handlers = get(s:srv, 'customNotificationHandlers', {})
call TTrue(has_key(s:handlers, 'lazyverilog/renameUnresolved'), 'handler registered with the server')
let s:Handler = s:handlers['lazyverilog/renameUnresolved']
let s:before = execute('messages')
call s:Handler(s:srv, {'method': 'lazyverilog/renameUnresolved', 'params': {'locations': []}})
call TEqual(execute('messages'), s:before, 'no locations: nothing said')
call TEqual(cavim#ui#find_buffer('CavimPreview') > 0
      \ && !empty(win_findbuf(cavim#ui#find_buffer('CavimPreview'))), 0, 'no locations: no preview')
call s:Handler(s:srv, {'method': 'lazyverilog/renameUnresolved',
      \ 'params': {'locations': ['rtl/core.sv:12', 'rtl/top.sv:40']}})
let s:pb = cavim#ui#find_buffer('CavimPreview')
call TEqual(getbufline(s:pb, 1, '$'), ['Rename applied. Unresolved locations (manual update needed):', '',
      \ '  rtl/core.sv:12', '  rtl/top.sv:40'], 'preview lists the locations (upstream wording)')
call TMatch(execute('messages'), '2 unresolved rename location(s); see preview window', 'and says how many')
call TEqual(win_getid(), win_findbuf(s:pb)[0], 'focus in the list, as upstream (nvim_open_win(buf, true))')
call cavim#ui#close_preview()

call TDone('test_save_autoarg')

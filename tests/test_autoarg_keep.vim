" autoarg_on_save never takes anything away: ports keep their order (a
" positional instance is rewired otherwise), comments and `ifdef lines stay,
" missing ports go last.  What it does not settle it says, once the file is
" written.  An edit on save that would delete `ifdef lines is refused.
execute 'source' fnameescape(expand('<sfile>:p:h') . '/lib.vim')
set nomore
let s:dir = TCopyFixture('autoarg_keep')
let s:orig = readfile(s:dir . '/keep.v')
execute 'edit' s:dir . '/keep.v'
call TTrue(TWaitForServer(), 'server ready')
call cavim#lsp#wait_parsed(bufnr('%'))
silent write
let s:want = copy(s:orig)
let s:want[5] = '             d, q,   // data'
call insert(s:want, '                 en', 6)
call TEqual(readfile(s:dir . '/keep.v'), s:want, 'en added last, nothing else touched')
if executable('iverilog')
  for s:def in ['', '-DDBG ']
    call system(printf('cd %s && iverilog -g2005 -t null %s keep.v', shellescape(s:dir), s:def))
    call TEqual(v:shell_error, 0, 'compiles ' . s:def)
  endfor
  call TEqual(trim(system(printf('cd %s && iverilog -g2005 -o tb.vvp keep.v tb.v && vvp -n tb.vvp | head -1', shellescape(s:dir)))),
        \ 'q=5', 'the positional instance is wired as before')
endif
call cavim#lsp#wait_parsed(bufnr('%'))
silent write
call TEqual(readfile(s:dir . '/keep.v'), s:want, 'a complete list is left alone')

" Two modules in one line: the second one is written first.
execute 'edit' s:dir . '/line.v'
silent %delete _
call setline(1, 'module a1 (x); input x, y; endmodule  module a2 (p); input p, q; endmodule')
call cavim#lsp#wait_parsed(bufnr('%'))
silent write
call TEqual(substitute(join(readfile(s:dir . '/line.v'), ' '), '\s\+', ' ', 'g'),
      \ 'module a1( x, y ); input x, y; endmodule module a2( p, q ); input p, q; endmodule', 'both lists are right')

" A port declared under an `ifdef only is not listed, and the save says so.
let s:split = readfile(s:dir . '/split.v')
execute 'edit' s:dir . '/split.v'
call cavim#lsp#wait_parsed(bufnr('%'))
unlet! g:cavim_last_notify
silent write
for s:i in range(100)
  if exists('g:cavim_last_notify') | break | endif
  sleep 20m
endfor
call TEqual(readfile(s:dir . '/split.v'), s:split, 'nothing written')
call TEqual(get(g:, 'cavim_last_notify', ''),
      \ 'AutoArg: split: extra declared under `ifdef: list by hand', 'the reason is shown')
call TMatch(execute('messages'), '\[Cavim\] AutoArg: split: extra', 'and kept in :messages')

" The menu says why there is nothing to do.
let g:cavim.test_selects = [-1]
call cavim#codeaction#open(2, 2)
call TTrue(index(g:cavim_last_select,
      \ 'AutoArg: generate port list for split  (unavailable: extra declared under `ifdef: list by hand)') >= 0,
      \ 'the action carries the reason: ' . string(g:cavim_last_select))

" ---- a server that would delete the block ------------------------------------
let s:bad = [{'range': {'start': {'line': 4, 'character': 0}, 'end': {'line': 7, 'character': 0}}, 'newText': ''}]
function! cavim#lsp#rpc(method, params, ...) abort
  if get(a:params, 'command', '') ==# 'lazyverilog.checkEdit'
    return {'result': {'files': 1, 'errors': []}}
  endif
  return {'result': a:method ==# 'textDocument/willSaveWaitUntil' ? s:bad : v:null}
endfunction
unlet! g:cavim_last_notify
call setline(1, '`define SPLIT 1')
silent write
for s:i in range(100)
  if exists('g:cavim_last_notify') | break | endif
  sleep 20m
endfor
let s:split[0] = '`define SPLIT 1'
call TEqual(readfile(s:dir . '/split.v'), s:split, 'saved without that edit')
call TMatch(get(g:, 'cavim_last_notify', ''), 'would delete 2 `ifdef/`endif line', 'and said so')
let s:bad = [{'range': {'start': {'line': 7, 'character': 2}, 'end': {'line': 7, 'character': 2}}, 'newText': ' '}]
silent write
call TEqual(getline(8), '   assign b = a;', 'another edit is applied')

call TDone('test_autoarg_keep')

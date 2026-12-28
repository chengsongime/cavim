" The outline of a file with thousands of symbols: in file order, and the
" positions of an ASCII text are taken as they are (patch lsp/0036); with other
" characters they are still translated.
execute 'source' fnameescape(expand('<sfile>:p:h') . '/lib.vim')
set nomore
let s:dir = tempname()
call mkdir(s:dir, 'p')
function! s:outline(name, extra) abort
  call writefile(['module ' . a:name . '(input wire clk);'] + map(range(3000), '"  " . a:extra . "wire sig_" . v:val . ";"')
        \ + ['endmodule'], s:dir . '/' . a:name . '.sv')
  execute 'edit' fnameescape(s:dir . '/' . a:name . '.sv')
  call TTrue(TWaitForServer(), 'server ready')
  call cavim#lsp#wait_parsed(bufnr('%'))
  let l:win = win_getid()
  let l:fn = cavim#lsp#server().fn
  let s:decoded = 0
  let s:Decode = l:fn.decodeRange
  let l:fn.decodeRange = function('s:count')
  let s:asked = 0
  let s:Ask = l:fn.getDocSymbols
  let l:fn.getDocSymbols = function('s:ask')
  CvOutline
  for l:i in range(500)
    let l:wid = bufwinid('LSP-Outline')
    if l:wid != -1 && line('$', l:wid) > 3000 | break | endif
    sleep 10m
  endfor
  let l:fn.decodeRange = s:Decode
  let l:fn.getDocSymbols = s:Ask
  call TEqual(s:asked, 1, a:name . ': asked for once')
  call TTrue(line('$', l:wid) > 3000, a:name . ': listed')
  let l:lines = map(copy(getwinvar(l:wid, 'lspSymbols').symbolsByLine), 'v:val.range.start.line')
  call TEqual(l:lines, sort(copy(l:lines), 'n'), a:name . ': sorted by line')
  call TTrue(len(l:lines) > 3000, a:name . ': all of them')
  call win_gotoid(l:wid)
  call search('^\s*sig_2500$')
  call feedkeys("\<CR>", 'x')
  call TEqual([win_getid(), expand('<cword>'), col('.')], [l:win, 'sig_2500', 8 + strlen(a:extra)], a:name . ': <CR> goes to the name')
  call win_execute(l:wid, 'quit')
  return s:decoded
endfunction
function! s:count(...) abort
  let s:decoded += 1
  return call(s:Decode, a:000)
endfunction
function! s:ask(...) abort
  let s:asked += 1
  return call(s:Ask, a:000)
endfunction
call TEqual(s:outline('ascii', ''), 0, 'ASCII: no position is translated')
call TTrue(s:outline('other', '/* é中 */ ') > 3000, 'other characters: they are')
call TDone('test_outline_large')

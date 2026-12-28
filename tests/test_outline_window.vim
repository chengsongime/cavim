" The outline stays with the file on the screen when a command changes others, has the
" new names, and looks the same however it was opened.
execute 'source' fnameescape(expand('<sfile>:p:h') . '/lib.vim')
set nomore hidden columns=120
let s:dir = TCopyFixture('connect_tops')
execute 'edit' fnameescape(s:dir . '/leaf.sv')
call TTrue(TWaitForServer(), 'server ready')
let s:src = win_getid()
function! s:wait(pat, there) abort
  for l:i in range(100)
    let l:b = bufnr('LSP-Outline')
    if (match(getbufline(l:b, 1, '$'), a:pat) >= 0) == a:there && line('$', bufwinid(l:b)) > 1
      return 1
    endif
    sleep 50m
  endfor
  return 0
endfunction

" The client's own command.
LspOutline open
call TTrue(s:wait('^\s*core$', 1), 'outline of leaf.sv')
let s:out = bufwinid('LSP-Outline')
call TEqual(map(['signcolumn', 'foldcolumn', 'conceallevel', 'concealcursor'], 'getwinvar(s:out, "&" . v:val)'), ['no', 0, 2, 'nc'], 'as with \o')

call win_gotoid(s:src)
call search('^module core')
call search('core')
LspRename kernel
call TEqual(getbufline(bufnr(s:dir . '/top.sv'), 2), ['    kernel u_core ();'], 'a file that was not loaded is changed')
call TTrue(s:wait('^\s*kernel$', 1), 'the new name: ' . string(getbufline('LSP-Outline', 1, '$')))
call TTrue(s:wait('^\s*src$', 1), 'still leaf.sv: ' . string(getbufline('LSP-Outline', 1, '$')))
call TEqual(win_getid(), s:src, 'the cursor stays in the source')
let g:cavim.test_confirms = [1]
CvUndo
call TTrue(s:wait('^\s*kernel$', 0) && s:wait('^\s*core$', 1), ':CvUndo: the old name again')

" gvim: a double click jumps, as in the tree and the lists.
call win_gotoid(s:out)
call search('^\s*dst$')
call feedkeys("\<2-LeftMouse>", 'xt')
call TEqual([win_getid(), getline('.')], [s:src, 'module dst (input logic i_irq);'], 'double click')
call TDone('test_outline_window')

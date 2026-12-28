" A file that is read again with as many lines as before: the server has to get
" the new text, or formatting writes the old lines back.
execute 'source' fnameescape(expand('<sfile>:p:h') . '/lib.vim')
set autoread
let s:dir = TCopyFixture('lint')
let s:file = s:dir . '/m_top.sv'
let s:old = ['module m_top;', '  logic   old_name;', 'endmodule']
let s:new = ['module m_top;', '  logic   new_name;', 'endmodule']
function! s:format() abort
  Format
  return [search('old_name', 'nw') > 0, search('new_name', 'nw') > 0]
endfunction
function! s:start() abort
  call writefile(s:old, s:file)
  execute 'edit!' fnameescape(s:file)
  call TTrue(TWaitForServer(), 'server ready')
  call cavim#lsp#wait_parsed(bufnr('%'))
endfunction

call s:start()
call writefile(s:new, s:file)
edit!
call TEqual(getline(2), s:new[1], 'read again')
call TEqual(s:format(), [0, 1], ':edit!: the new text is formatted')

" Changed on disk by somebody else (git checkout), noticed by Vim.
call s:start()
sleep 1100m
call writefile(s:new, s:file)
checktime
call TEqual(getline(2), s:new[1], 'reloaded')
call TEqual(s:format(), [0, 1], ':checktime: the new text is formatted')

" An edit thrown away.
call s:start()
call setline(2, '  logic   new_name;')
sleep 100m
edit!
call TEqual(s:format(), [1, 0], 'an edit undone by :edit! is gone in the server, too')
call s:start()
call setline(2, '  logic   new_name;')
sleep 100m
bdelete!
execute 'edit' fnameescape(s:file)
call TEqual(s:format(), [1, 0], '... and one undone by :bdelete!')
" The next edits go on from the right text.
call append(2, '  logic   third;')
Format
call TEqual(map(getline(2, '$'), 'trim(v:val)'), ['logic old_name;', 'logic third;', 'endmodule'], 'later edits reach the server')
call TTrue(!empty(maparg('gd', 'n')), 'the buffer has its keys again')
call TDone('test_reload')

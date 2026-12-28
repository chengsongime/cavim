" A document keeps its URI while Vim changes the name of its buffer (symbolic
" links, :cd), and becomes another one when the user renames it (patch
" lsp/0012).
execute 'source' fnameescape(expand('<sfile>:p:h') . '/lib.vim')
set nomore columns=160
let s:real = resolve(TCopyFixture('paths'))
let s:link = s:real . '-link'
call system('ln -s ' . shellescape(s:real) . ' ' . shellescape(s:link))
execute 'cd' fnameescape(s:link)

" Whether the buffer has diagnostics of severity error (a:want 1) or none.  Not
" right after wait_parsed(): the server's messages have no version, and one for
" another reason (project index, background compilation) can still be about the
" text before the edit.
function! s:errors(want) abort
  return cavim#lsp#wait_parsed(bufnr('%')) && s:wait(
        \ '!empty(filter(lsp#diag#GetDiagsForBuf(), "get(v:val, \"severity\", 0) == 1")) == ' . a:want)
endfunction
function! s:wait(cond) abort
  for l:i in range(200)
    if eval(a:cond)
      return 1
    endif
    sleep 50m
  endfor
  return 0
endfunction
function! s:formats() abort
  call append(line('$') - 1, '            wire          crooked ;')
  Format
  let l:ok = getline(line('$') - 1) =~# '^  wire crooked;$'
  silent undo
  silent! undo
  return l:ok
endfunction

" ---- a project reached through a symbolic link --------------------------------
execute 'edit' fnameescape(s:link . '/rtl/leaf.sv')
let s:leaf = bufnr('%')
call TTrue(TWaitForServer(), 'server ready')
let s:uri = cavim#lsp#buffer_uri()
call TMatch(s:uri, '-link/rtl/leaf\.sv$', 'opened by the name with the link')
call TTrue(s:wait('type(cavim#lsp#execute("lazyverilog.rtlTreeReverse", [s:uri]).result) == v:t_dict'
      \ . ' && len(cavim#lsp#execute("lazyverilog.rtlTreeReverse", [s:uri]).result.children) == 2'), 'project indexed')

" The tree counts the open file once, not by its link and by its real path.
execute 'edit' fnameescape(s:link . '/rtl/mid.sv')
call cavim#lsp#wait_parsed(bufnr('%'))
let s:tree = cavim#lsp#execute('lazyverilog.rtlTree', [cavim#lsp#buffer_uri()]).result
call TEqual(map(copy(s:tree.children), 'v:val.inst'), ['u_leaf'], 'each instance once')
call TEqual(s:tree.children[0].file, s:uri, 'the open file is shown as it was opened')
CvImpact leaf
lclose
CvImpact leaf
call TEqual(getloclist(0, {'title': 1}).title =~# 'leaf', 1, 'a second CvImpact works')
lclose

" A list with the real path makes Vim rename the buffer.
execute 'buffer' s:leaf
call setloclist(0, [{'filename': s:real . '/rtl/leaf.sv', 'lnum': 2, 'text': 'x'}])
lopen | lclose
execute 'cd' fnameescape(s:link)
call TEqual(fnamemodify(bufname(s:leaf), ':p'), s:real . '/rtl/leaf.sv', 'Vim changed the name')
call TEqual(cavim#lsp#buffer_uri(), s:uri, 'the URI stays')
call TTrue(s:formats(), ':Format works')
call setline(12, '    assign o_busy = ;')
call TTrue(s:errors(1), 'an edit gives diagnostics')
silent undo
call TTrue(s:errors(0), 'and the correction clears them')
Lint
let s:hints = len(getqflist())
call TTrue(s:hints > 0, 'Lint finds the port names')

" Edits by the server fit the text of now.
call append(0, ['// one', '// two'])
call cursor(6, 28)
call TEqual(expand('<cword>'), 'rst_n', 'cursor on the port')
call cavim#lsp#wait_parsed(bufnr('%'))
LspRename rst_x
call TTrue(s:wait('getbufline(bufnr("rtl/mid.sv"), 1, "$")->join("\n") =~# "rst_x"'), 'renamed in the other file')
call TEqual(getbufline(bufnr('rtl/mid.sv'), 10), ['        /* 复位 */ .rst_x (rst_n),'], 'connection renamed')
call TEqual(map(getline(1, '$'), 'v:val =~# "rst_n"')->max(), 0, 'every use in the file itself')
call TEqual(getline(6), '    input  logic       rst_x,', 'the port')
silent! %bwipeout!

" ---- the user renames a buffer -------------------------------------------------
execute 'cd' fnameescape(s:real)
edit rtl/sink.sv
call cavim#lsp#wait_parsed(bufnr('%'))
let s:old = cavim#lsp#buffer_uri()
saveas rtl/sink2.sv
call TMatch(cavim#lsp#buffer_uri(), '/rtl/sink2\.sv$', ':saveas: new URI')
call TTrue(s:formats(), ':saveas: :Format works')
call setline(5, '    logic = ;')
call TTrue(s:errors(1), ':saveas: diagnostics')
call TEqual(cavim#lsp#execute('lazyverilog.rtlTree', [s:old]).result, v:null, 'the old document is closed')
file rtl/sink3.sv
call setline(5, '    logic hold_q;')
call TTrue(s:errors(0), ':file: diagnostics of the new document')
call TTrue(s:formats(), ':file: :Format works')

new
set filetype=systemverilog
call setline(1, ['module fresh;', '    assign b = ;', 'endmodule'])
write rtl/fresh.sv
call TMatch(cavim#lsp#buffer_uri(), '/rtl/fresh\.sv$', 'first :write: new URI')
call TTrue(s:errors(1), 'first :write: diagnostics')
call TTrue(!empty(maparg('gd', 'n')), 'keys stay')
call TDone('test_document_uri')

" A file is found among the buffers by its whole name: bufnr() with a string
" also takes a buffer whose name only begins with it.  With a copy such as
" mid.sv.txt (or foo.vh next to foo.v) open and the file itself not, the edits
" of a command went into the copy.
execute 'source' fnameescape(expand('<sfile>:p:h') . '/lib.vim')
set nomore columns=160
let s:dir = resolve(TCopyFixture('paths'))
execute 'cd' fnameescape(s:dir)
let s:mid = readfile('rtl/mid.sv')
call writefile(s:mid, 'rtl/mid.sv.txt')

function! s:wait(cond) abort
  for l:i in range(200)
    if eval(a:cond)
      return 1
    endif
    sleep 50m
  endfor
  return 0
endfunction
function! s:messages() abort
  return substitute(execute('messages'), '\n', ' ', 'g')
endfunction

" ---- the helper ------------------------------------------------------------------
edit rtl/mid.sv.txt
let s:copy = bufnr('%')
call TEqual(cavim#lsp#file_bufnr(s:dir . '/rtl/mid.sv'), -1, 'not the buffer of the copy')
call TEqual(bufexists('rtl/mid.sv'), 0, 'and none is made')
call TEqual(cavim#lsp#file_bufnr(s:dir . '/rtl/mid.sv.txt'), s:copy, 'the copy by its own name')
call TEqual(cavim#lsp#file_bufnr(''), -1, 'no name')
call system('ln -s ' . shellescape(s:dir) . ' ' . shellescape(s:dir . '-link'))
call TEqual(cavim#lsp#file_bufnr(s:dir . '-link/rtl/mid.sv.txt'), s:copy, 'through a symbolic link')
call TEqual(fnamemodify(bufname(s:copy), ':p'), s:dir . '/rtl/mid.sv.txt', 'which keeps its name')

" ---- CvUpdate and its undo, the copy in a window --------------------------------
split rtl/leaf.sv
call TTrue(TWaitForServer(), 'server ready')
let s:uri = cavim#lsp#buffer_uri()
call TTrue(s:wait('type(cavim#lsp#execute("lazyverilog.rtlTreeReverse", [s:uri]).result) == v:t_dict'
      \ . ' && len(cavim#lsp#execute("lazyverilog.rtlTreeReverse", [s:uri]).result.children) == 2'), 'project indexed: ' . string(cavim#lsp#execute('lazyverilog.rtlTreeReverse', [s:uri])))
call setline(6, '    input  logic       i_new,')
call append(6, '    output logic [7:0] o_q,')
silent write
call cavim#lsp#wait_parsed(bufnr('%'))
messages clear
call cavim#config_set({'test_selects': [1, 0], 'test_confirms': [1, 1]})
CvUpdate leaf
call TEqual(getbufline(s:copy, 1, '$'), s:mid, 'CvUpdate leaves the copy alone')
call TMatch(join(readfile('rtl/mid.sv'), "\n"), '\.i_new\s*()', 'and updates the file: ' . s:messages())
execute 'bwipeout!' cavim#lsp#file_bufnr(s:dir . '/rtl/mid.sv')
call TEqual(cavim#lsp#file_bufnr(s:dir . '/rtl/mid.sv'), -1, 'the file has no buffer again')
call cavim#config_set({'test_confirms': [1]})
ConnectUndo
call TEqual(getbufline(s:copy, 1, '$'), s:mid, 'ConnectUndo leaves the copy alone')
call TEqual(readfile('rtl/mid.sv'), s:mid, 'and restores the file: ' . s:messages())
call TDone('test_file_buffers')

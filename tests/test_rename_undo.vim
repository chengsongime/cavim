" :CvUndo takes a rename back in every file; u does so in one.
execute 'source' fnameescape(expand('<sfile>:p:h') . '/lib.vim')
set nomore hidden
let s:dir = TCopyFixture('connect_tops')
execute 'edit' fnameescape(s:dir . '/top.sv')
let s:top = getline(1, '$')
let s:other = bufnr('%')
call cursor(2, 10)
execute 'edit' fnameescape(s:dir . '/leaf.sv')
call TTrue(TWaitForServer(), 'server ready')
let s:leaf = getline(1, '$')
call search('^module core')
call search('core')
messages clear
LspRename kernel
call TTrue(getline(1, '$') !=# s:leaf, 'renamed here: ' . execute('messages'))
call TEqual(getbufline(s:other, 2), ['    kernel u_core ();'], 'and in the other file')
" One message says all that is to know.
call TEqual(filter(split(execute('messages'), "\n"), 'v:val =~# "^\\[Cavim\\]"'),
      \ ['[Cavim] Rename: core -> kernel, 3 places in 3 files; 2 other files not saved, :wall; :cvundo takes all back'], 'one message')
let g:cavim.test_confirms = [2]
CvUndo
call TTrue(getline(1, '$') !=# s:leaf, 'cancelled: stays renamed')
let g:cavim.test_confirms = [1]
CvUndo
call TEqual(getline(1, '$'), s:leaf, 'this file is as before')
call TEqual(getbufline(s:other, 1, '$'), s:top, 'the other file too')
call TEqual([&modified, getbufvar(s:other, '&modified')], [0, 0], 'nothing left to save')
call TMatch(execute('messages'), 'CvUndo: undid core -> kernel\%(\n\|$\)', 'says what, and nothing of files to save')
call TEqual(getbufinfo(s:other)[0].lnum, 2, 'a file in no window keeps its place')

" u in this file first: :CvUndo does the rest.
call search('^module core')
call search('core')
LspRename kernel
silent undo
call TEqual(getline(1, '$'), s:leaf, 'u took it back here')
let g:cavim.test_confirms = [1]
messages clear
CvUndo
call TEqual(getbufline(s:other, 1, '$'), s:top, ':CvUndo in the other file: ' . execute('messages'))
call TEqual(getline(1, '$'), s:leaf, 'and leaves this one')
LspRename kernel
silent undo
for s:name in ['top.sv', 'axi_top.sv']
  execute 'buffer' bufnr(s:dir . '/' . s:name)
  silent undo
endfor
execute 'buffer' bufnr(s:dir . '/leaf.sv')
let g:cavim.test_confirms = []
messages clear
CvUndo
call TMatch(execute('messages'), 'CvUndo: nothing to do, all files are as before the rename already', 'u in every file')

" Changed since: nothing is undone.
call search('^module core')
call search('core')
LspRename kernel
call append('$', '// later')
let s:now = getline(1, '$')
CvUndo
call TEqual(getline(1, '$'), s:now, 'nothing undone')
call TMatch(execute('messages'), 'changed since the rename', 'says why')
call TMatch(execute('messages'), 'Take the later change back with u in that file, then :cvundo again', 'and the way out')
silent undo
let g:cavim.test_confirms = [1]
CvUndo
call TEqual(getline(1, '$'), s:leaf, 'which works')

" Saved with the new name: after the undo the files on disk still have it.
call search('^module core')
call search('core')
LspRename kernel
silent wall
messages clear
let g:cavim.test_confirms = [1]
CvUndo
call TEqual(getline(1, '$'), s:leaf, 'undone after :wall')
call TTrue(readfile(s:dir . '/top.sv') !=# s:top, 'the other file on disk is not')
call TMatch(execute('messages'), 'CvUndo: undid core -> kernel; 2 other files not saved, :wall', 'says so')
silent wall
call TEqual(readfile(s:dir . '/top.sv'), s:top, 'as before after :wall')
call TDone('test_rename_undo')

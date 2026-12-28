" :CvProjectAdd for a file that is not on disk (a :w that failed) adds nothing and
" says what to do: a filelist with it stops every tool.
execute 'source' fnameescape(expand('<sfile>:p:h') . '/lib.vim')
set nomore hidden
let s:dir = resolve(tempname())
call mkdir(s:dir . '/rtl', 'p')
call writefile(['[design]', 'vcode = "all.f"'], s:dir . '/lazyverilog.toml')
let s:list = ['rtl/a.sv', 'rtl/gone.sv']
call writefile(s:list, s:dir . '/all.f')
call writefile(['module A;', 'endmodule'], s:dir . '/rtl/a.sv')
let g:cavim.extras = {'new_file_template': 0}
function! s:add(arg) abort
  messages clear
  execute 'CvProjectAdd' a:arg
  return execute('messages')
endfunction

execute 'edit' fnameescape(s:dir . '/rtl/new dir/b.sv')
call setline(1, ['module B;', 'endmodule'])
try
  silent write
  call TTrue(0, 'the :w fails')
catch /E212/
endtry
call TMatch(s:add(''), 'CvProjectAdd: make the directory \S*rtl/new dir and save the file with :w first', 'no directory')
call TEqual(readfile(s:dir . '/all.f'), s:list, 'nothing added')
call mkdir(expand('%:h'))
silent write
call TMatch(s:add(''), 'rtl/new dir/b\.sv.* added to .*all\.f', 'and what it says works')
let s:list = readfile(s:dir . '/all.f')
call TEqual(len(s:list), 3, 'one line more')

execute 'edit' fnameescape(s:dir . '/rtl/c`x`[1].sv')
call setline(1, ['module C;', 'endmodule'])
call TMatch(s:add(''), 'CvProjectAdd: save the file with :w first, it is not on disk: .*rtl/c`x`\[1\]\.sv', 'never written')
call TMatch(s:add(fnameescape(s:dir) . '/rtl/typo.sv'), 'CvProjectAdd: \S*rtl/typo\.sv is not on disk', 'a file by its name')
call system('ln -s nothing ' . shellescape(s:dir . '/rtl/d.sv'))
call TMatch(s:add(fnameescape(s:dir) . '/rtl/d.sv'), 'CvProjectAdd: \S*rtl/d\.sv is no file that can be read', 'a link to nothing')
call TMatch(s:add(fnameescape(s:dir) . '/rtl/gone.sv'), 'is in the filelist already', 'one that is listed')
call TEqual(readfile(s:dir . '/all.f'), s:list, 'nothing added by any of them')
" An empty file on disk is a file.
call writefile([], s:dir . '/rtl/empty.sv')
call TMatch(s:add(fnameescape(s:dir) . '/rtl/empty.sv'), 'rtl/empty\.sv added to', 'an empty file')
call TDone('test_project_add_unsaved')

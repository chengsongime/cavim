" :CvProjectAdd: a new file into the filelist, beside those of its directory and
" written like them.
execute 'source' fnameescape(expand('<sfile>:p:h') . '/lib.vim')
set nomore hidden
let s:dir = resolve(tempname())
for s:d in ['rtl', 'tb', 'ip', 'sim'] | call mkdir(s:dir . '/' . s:d, 'p') | endfor
function! s:write(file, lines) abort
  call writefile(a:lines, s:dir . '/' . a:file)
endfunction
call s:write('lazyverilog.toml', ['[design]', 'vcode = "sim/all.f"', '[profile.tb]', 'vcode = "sim/tb.f"'])
let $CV_ADD_RTL = s:dir . '/rtl'
call s:write('sim/all.f', ['+define+A', '-F ../ip/ip.f', '// the design', '  $CV_ADD_RTL/a_pkg.sv', '  $CV_ADD_RTL/a.sv // first',
      \ '../tb/x.sv', '+incdir+../inc'])
call s:write('ip/ip.f', ['core.sv'])
for s:f in ['rtl/a_pkg.sv', 'rtl/a.sv', 'tb/x.sv', 'ip/core.sv', 'rtl/new.sv', 'rtl/new_pkg.sv', 'ip/new_ip.sv', 'top.sv']
  call s:write(s:f, ['module ' . toupper(fnamemodify(s:f, ':t:r')) . ';', 'endmodule'])
endfor
function! s:add(file) abort
  execute 'edit' fnameescape(s:dir . '/' . a:file)
  return execute('CvProjectAdd')
endfunction

call TMatch(s:add('rtl/new.sv'), '\$CV_ADD_RTL/new\.sv added to .*sim/all\.f, line 6', 'said where')
call TMatch(s:add('rtl/new_pkg.sv'), 'line 5', 'a package')
call s:add('ip/new_ip.sv')
call s:add('top.sv')
call TEqual(readfile(s:dir . '/sim/all.f'), ['+define+A', '-F ../ip/ip.f', '// the design', '  $CV_ADD_RTL/a_pkg.sv',
      \ '  $CV_ADD_RTL/new_pkg.sv', '  $CV_ADD_RTL/a.sv // first', '  $CV_ADD_RTL/new.sv', '../tb/x.sv', '+incdir+../inc',
      \ s:dir . '/top.sv'], 'behind its directory, packages first, others at the end')
call TEqual(readfile(s:dir . '/ip/ip.f'), ['core.sv', 'new_ip.sv'], 'in the list that has its directory')
let s:all = readfile(s:dir . '/sim/all.f')
call TMatch(s:add('rtl/new.sv'), 'is in the filelist already', 'twice')
call TEqual(readfile(s:dir . '/sim/all.f'), s:all, 'not listed twice')

" The server reads the list again: the new file is one of the project.
call TTrue(TWaitForServer(), 'server ready')
call s:write('rtl/late.sv', ['module LATE;', 'endmodule'])
execute 'edit' fnameescape(s:dir . '/rtl/late.sv')
call TMatch(execute('CvLint'), 'not in the filelist (:cvprojectadd adds it): checked by itself', ':CvLint names the command')
call execute('CvProjectAdd')
for s:i in range(40)
  let s:said = execute('CvLint')
  if s:said !~# 'not in the filelist' | break | endif
  sleep 100m
endfor
call TFalse(s:said =~# 'not in the filelist', 'and after it there is nothing to say: ' . s:said)

" Refused: a filelist with changes that are not saved, other files, no filelist.
execute 'edit' fnameescape(s:dir . '/sim/all.f')
call append(0, '// mine')
call s:write('rtl/more.sv', ['module MORE;', 'endmodule'])
let s:all = readfile(s:dir . '/sim/all.f')
call TMatch(s:add('rtl/more.sv'), 'has unsaved changes', 'a changed filelist')
call TEqual(readfile(s:dir . '/sim/all.f'), s:all, 'is left alone')
execute 'edit' fnameescape(s:dir . '/lazyverilog.toml')
call TMatch(execute('CvProjectAdd'), 'shows no \.sv or \.v file', 'no RTL')
execute 'bwipeout!' fnameescape(s:dir . '/sim/all.f')
call s:write('lazyverilog.toml', ['[design]', 'vcode = ["rtl/a.sv"]'])
call TMatch(s:add('rtl/more.sv'), 'listed in lazyverilog.toml itself', 'an inline list')
call TDone('test_project_add')

" :CvProjectAdd for the first file of a new directory: in front of the files that use
" it and in the form of the other entries, not as a path of one user's home; and a
" filelist that is open in a buffer shows the new line without a question.
execute 'source' fnameescape(expand('<sfile>:p:h') . '/lib.vim')
set nomore hidden noautoread
let s:dir = resolve(tempname())
function! s:write(file, lines) abort
  call mkdir(fnamemodify(s:dir . '/' . a:file, ':h'), 'p')
  call writefile(a:lines, s:dir . '/' . a:file)
endfunction
let s:list = ['+incdir+../rtl/inc', '../ip/common/fifo.sv', '../rtl/top_pkg.sv', '../rtl/gpio/gpio_pkg.sv', '../rtl/gpio/gpio.sv',
      \ '../rtl/domain.sv', '../rtl/top.sv', '../rtl/test/tb_top.sv']
call s:write('lazyverilog.toml', ['[design]', 'vcode = "sim/all.f"', 'run_dir = "sim"'])
for s:f in map(filter(copy(s:list), 'v:val =~# "^\\.\\."'), 'v:val[3:]')
      \ + ['rtl/pwm/pwm.sv', 'rtl/pwm/pwm_pkg.sv', 'rtl/gpio/deep/pad.sv', 'ip/other/x.sv', 'model/m.sv']
  call s:write(s:f, ['module ' . toupper(fnamemodify(s:f, ':t:r')) . ';', 'endmodule'])
endfor
call s:write('sim/all.f', s:list)
function! s:add(file) abort
  execute 'edit' fnameescape(s:dir . '/' . a:file)
  return execute('CvProjectAdd')
endfunction

" The list is on screen in a buffer of its own.
execute 'edit' fnameescape(s:dir . '/sim/all.f')
let s:buf = bufnr('%')
" (:checktime looks at the time of the file in seconds: an older one here)
call system('touch -d "2 minutes ago" ' . shellescape(s:dir . '/sim/all.f'))
checktime
edit!

call TMatch(s:add('rtl/pwm/pwm.sv'), '\.\./rtl/pwm/pwm\.sv added to .*sim/all\.f, line 6', 'relative, and said where')
call insert(s:list, '../rtl/pwm/pwm.sv', 5)
call TEqual(readfile(s:dir . '/sim/all.f'), s:list, 'before the files of the directory above')
call TEqual(getbufline(s:buf, 1, '$'), s:list, 'the open buffer of the filelist has the line')
call TEqual([getbufvar(s:buf, '&modified'), &g:autoread, getbufvar(s:buf, '&autoread')], [0, 0, 0], "and its 'autoread' is as it was")

call s:add('rtl/pwm/pwm_pkg.sv')
call insert(s:list, '../rtl/pwm/pwm_pkg.sv', 5)
call TEqual(readfile(s:dir . '/sim/all.f'), s:list, 'the second file beside the first, packages in front')
call s:add('rtl/gpio/deep/pad.sv')
call insert(s:list, '../rtl/gpio/deep/pad.sv', index(s:list, '../rtl/gpio/gpio_pkg.sv'))
let s:got = readfile(s:dir . '/sim/all.f')
call TTrue(index(s:got, '../rtl/gpio/deep/pad.sv') >= 0, 'a directory below one that is listed')
let s:at = index(s:got, '../rtl/gpio/deep/pad.sv')
call TTrue(s:at >= index(s:got, '../rtl/top_pkg.sv') && s:at < index(s:got, '../rtl/domain.sv'), 'near it: line ' . s:at)
call s:add('ip/other/x.sv')
call TTrue(index(readfile(s:dir . '/sim/all.f'), '../ip/other/x.sv') > 0, 'below ip')
call s:add('model/m.sv')
call TEqual(readfile(s:dir . '/sim/all.f')[-1], '../model/m.sv', 'nothing in common: at the end, relative')
call TEqual(getbufline(s:buf, 1, '$'), readfile(s:dir . '/sim/all.f'), 'the buffer again')

" A list with a variable for the directory keeps it.
let $CV_NEAR = s:dir . '/rtl'
call s:write('sim/all.f', ['$CV_NEAR/top_pkg.sv', '$CV_NEAR/gpio/gpio.sv', '$CV_NEAR/top.sv'])
call s:add('rtl/pwm/pwm.sv')
call TEqual(readfile(s:dir . '/sim/all.f'), ['$CV_NEAR/top_pkg.sv', '$CV_NEAR/gpio/gpio.sv', '$CV_NEAR/pwm/pwm.sv', '$CV_NEAR/top.sv'],
      \ 'written with $CV_NEAR')

" A path with a blank stands in quotes, as VCS and the server read it, and is found
" there again.
for s:f in ['rtl/two words.sv', 'rtl/new dir/x.sv', 'rtl/new dir/y.sv']
  call s:write(s:f, ['module X;', 'endmodule'])
  call TMatch(s:add(s:f), 'CvProjectAdd: "$CV_NEAR/' . s:f[4:] . '" added to .*; only VCS reads a path with a blank, SpyGlass and Verdi do not', s:f)
  call TMatch(s:add(s:f), 'is in the filelist already', s:f . ' again')
endfor
let s:got = readfile(s:dir . '/sim/all.f')
call TEqual(filter(copy(s:got), 'v:val =~# "\""'), ['"$CV_NEAR/new dir/x.sv"', '"$CV_NEAR/new dir/y.sv"', '"$CV_NEAR/two words.sv"'], 'in quotes, beside each other')
call TEqual(filter(copy(s:got), 'v:val !~# "\""'), ['$CV_NEAR/top_pkg.sv', '$CV_NEAR/gpio/gpio.sv', '$CV_NEAR/pwm/pwm.sv', '$CV_NEAR/top.sv'], 'the others stay')
call s:write('rtl/pwm/pwm2.sv', ['module X;', 'endmodule'])
call TTrue(s:add('rtl/pwm/pwm2.sv') !~# 'blank', 'no word of it for another path')
call TDone('test_project_add_near')

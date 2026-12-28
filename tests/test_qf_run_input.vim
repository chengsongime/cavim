" The preview of a run's messages on files that are not plain UTF-8: the text is
" readable, and the comparison with the run's input is one of the file's bytes.
execute 'source' fnameescape(expand('<sfile>:p:h') . '/lib.vim')
set encoding=utf-8 fileencodings=ucs-bom,utf-8,gb18030,latin1
let s:dir = TCopyFixture('eda_proj')
let s:gbk = '// ' . iconv('时钟复位', 'utf-8', 'gb18030')
function! s:prepend(file, line) abort
  call writefile([a:line] + readfile(s:dir . '/' . a:file, 'b'), s:dir . '/' . a:file, 'b')
endfunction
call s:prepend('rtl/m_leaf.sv', s:gbk)
call s:prepend('rtl/m_top.sv', s:gbk)
call writefile(["\xef\xbb\xbf// 时钟", 'module m_bom;', 'endmodule'], s:dir . '/rtl/m_bom.sv')
let s:fake = s:dir . '/fake-vcs.sh'
call writefile(['#!/bin/sh', 'prev=""',
      \ 'for a in "$@"; do [ "$prev" = "-l" ] && log="$a"; prev="$a"; done',
      \ 'printf "Error-[IND] Undeclared\nrtl/m_leaf.sv, 2\n\nWarning-[UI] Unused\nrtl/m_top.sv, 2\n\nWarning-[UI] Unused\nrtl/m_bom.sv, 1\n" > "$log"',
      \ 'exit 1'], s:fake)
call setfperm(s:fake, 'rwxr-xr-x')
call writefile(['m_bom.sv'], s:dir . '/rtl/design.f', 'a')
call cavim#config_set({'eda': {'vcs': s:fake, 'open_quickfix': 1}})
execute 'edit' fnameescape(s:dir . '/rtl/m_leaf.sv')
call TEqual(&fileencoding, 'gb18030', 'a GBK file')
let s:win = win_getid()
Vcs
call TEqual(cavim#eda#wait('VCS', 20000), 1, 'compiler finished')
function! s:preview(n, label, text) abort
  copen
  call cursor(a:n, 1)
  normal p
  let l:ids = filter(popup_list(), 'popup_getoptions(v:val).title =~# " / "')
  call TEqual(len(l:ids), 1, 'one preview')
  let l:lines = getbufline(winbufnr(get(l:ids, 0, 0)), 1, 3)
  call TMatch(get(l:lines, 0, ''), a:label, 'version ' . a:n)
  call TMatch(get(l:lines, 1, ''), a:text . '$', 'text ' . a:n)
  call win_gotoid(s:win)
endfunction
call s:preview(1, 'buffer / matches run input', '// 时钟复位')
call s:preview(2, 'disk / matches run input', '// 时钟复位')
execute 'edit' fnameescape(s:dir . '/rtl/m_bom.sv')
call TEqual([&bomb, getline(1)], [1, '// 时钟'], 'a byte order mark')
call s:preview(3, 'buffer / matches run input', '// 时钟')
call setline(1, '// 改')
call s:preview(3, 'unsaved buffer / differs from run input', '// 改')
call TDone('test_qf_run_input')

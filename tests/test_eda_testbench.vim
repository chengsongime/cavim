" SpyGlass with a profile selected whose top is the testbench: the design of
" [design] is offered, and checked with its own filelist and directory.
execute 'source' fnameescape(expand('<sfile>:p:h') . '/lib.vim')
let s:dir = TCopyFixture('eda_proj')
let s:toml = readfile(s:dir . '/lazyverilog.toml')
call writefile(['module CHECK_IT;', '  logic a;', 'endmodule'], s:dir . '/check_it.sv')
let s:vcode = matchstr(filter(copy(s:toml), 'v:val =~# "^vcode"')[0], '"\zs[^"]*')
call writefile(readfile(s:dir . '/' . s:vcode) + ['check_it.sv'], s:dir . '/sim.f')
call writefile(insert(s:toml, 'top = "m_top"', index(s:toml, '[design]') + 1)
      \ + ['', '[profile.sim]', 'vcode = "sim.f"', 'top = "CHECK_IT"', '', '[profile.syn]', 'top = "m_mid"'], s:dir . '/lazyverilog.toml')
call writefile(['#!/bin/sh', 'exit 0'], s:dir . '/spyglass.sh')
call setfperm(s:dir . '/spyglass.sh', 'rwxr-xr-x')
call cavim#config_set({'eda': {'spyglass': s:dir . '/spyglass.sh', 'open_quickfix': 0}, 'test_confirms': []})
execute 'edit' s:dir . '/rtl/m_top.sv'
call TTrue(TWaitForServer(), 'server runs')

function! s:prj() abort
  call cavim#eda#wait('SpyGlass', 20000)
  return join(readfile(cavim#eda#job_info('SpyGlass').cmd[3]), "\n")
endfunction
CvProjectSwitch sim
for s:i in range(100)
  if has_key(get(cavim#width#query(cavim#lsp#buffer_uri(), ['CHECK_IT']), 'CHECK_IT', {}), 'ports') | break | endif
  sleep 100m
endfor
let g:cavim.test_confirms = [1]
call TEqual(cavim#eda#spyglass('lint/lint_rtl'), 1, 'started')
let s:text = s:prj()
call TMatch(s:text, 'top\s\+m_top\>', 'on the design')
call TFalse(s:text =~# 'sim\.f', 'with the filelist of [design]')
let g:cavim.test_confirms = [2]
call cavim#eda#spyglass('lint/lint_rtl')
call TMatch(s:prj(), 'top\s\+CHECK_IT\>', 'on the testbench when asked to')
let s:id = cavim#eda#job_info('SpyGlass').id
let g:cavim.test_confirms = [0]
call TEqual([cavim#eda#spyglass('lint/lint_rtl'), cavim#eda#job_info('SpyGlass').id], [0, s:id], 'cancelled: no run')

" A profile for synthesis is a design: no question.
CvProjectSwitch syn
let g:cavim.test_confirms = []
call TEqual(cavim#eda#spyglass('lint/lint_rtl'), 1, 'syn: started')
call TMatch(s:prj(), 'top\s\+m_mid\>', 'syn: its own top')
call TDone('test_eda_testbench')

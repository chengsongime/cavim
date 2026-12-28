" Run identity and preview version labels without a commercial license.
execute 'source' fnameescape(expand('<sfile>:p:h') . '/lib.vim')
set nomore hidden
let s:dir = TCopyFixture('eda_proj')
let s:fake = s:dir . '/fake-vcs.sh'
call writefile(['#!/bin/sh', 'prev=""',
      \ 'for a in "$@"; do [ "$prev" = "-l" ] && log="$a"; prev="$a"; done',
      \ 'printf "Error-[IND] Undeclared\nrtl/m_leaf.sv, 5\n\nWarning-[UI] Unused\nrtl/m_top.sv, 5\n" > "$log"',
      \ 'exit 1'], s:fake)
call setfperm(s:fake, 'rwxr-xr-x')
call cavim#config_set({'eda': {'vcs': s:fake, 'open_quickfix': 1}})
execute 'edit' fnameescape(s:dir . '/rtl/m_leaf.sv')
let s:win = win_getid()
Vcs
call TEqual(cavim#eda#wait('VCS', 20000), 1, 'compiler finished')
call TEqual(map(filter(getwininfo(), 'v:val.quickfix'), 'v:val.height'), [3], 'the list window is as high as its rows need')
let s:id = getqflist({'id':0}).id
function! s:version(n, pattern) abort
  copen
  call cursor(a:n, 1)
  call cavim#eda#qf_detail()
  normal p
  call cavim#eda#qf_detail()
  let l:ids = filter(popup_list(), 'popup_getoptions(v:val).title =~# " / "')
  call TEqual(len(l:ids), 1, 'one preview')
  call TMatch(getbufline(winbufnr(l:ids[0]), 1)[0], a:pattern, 'version')
  call win_gotoid(s:win)
  call TFalse(cavim#qf#visible(), 'leaving closes popup')
endfunction
call s:version(1, 'buffer / matches run input')
call s:version(2, 'disk / matches run input')
call setline(1, '// changed outside preview')
call writefile(['// changed'], s:dir . '/rtl/m_top.sv', 'a')
VcsLog
call s:version(1, 'unsaved buffer / differs from run input')
call s:version(2, 'disk / differs from run input')
let g:cavim.test_selects = [0,1]
CvQf
call TEqual(getqflist({'id':0}).id, s:id, 'older run selected by id')
call win_gotoid(s:win)
let s:run = cavim#eda#job_info('VCS').run
call writefile(['{'], s:run.dir . '/run.json')
call cavim#config_set({'eda': {'log_base':s:dir}})
VcsLog
call s:version(1, 'run version unknown')
call TDone('test_qf_run')

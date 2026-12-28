" Real VCS and SpyGlass runs on testdata/eda_proj (skipped where the tools
" are not installed; cavim-selftest runs it, too).
execute 'source' fnameescape(expand('<sfile>:p:h') . '/lib.vim')

if !executable('vcs') || !executable('spyglass')
  call TNote('vcs/spyglass not in PATH')
  call TDone('test_eda_tools SKIPPED')
endif

let s:dir = TCopyFixture('eda_proj')
execute 'edit' s:dir . '/rtl/m_leaf.sv'
call cavim#config_set({'eda': {'open_quickfix': 1}})

" --- :Vcs ---------------------------------------------------------------------
Vcs
call TTrue(cavim#eda#running('VCS'), 'VCS started in background')
call TTrue(bufnr('%') > 0 && mode() ==# 'n', 'editor stays usable while VCS runs')
call TEqual(cavim#eda#wait('VCS', 300000), 255, 'VCS exit status (undeclared identifier is an error)')
let s:qf = getqflist({'title': 1, 'items': 1})
call TEqual(s:qf.title, 'VCS run ' . cavim#eda#job_info('VCS').id, 'VCS results in quickfix (title names the run)')
let s:err = filter(copy(s:qf.items), 'v:val.type ==# "E"')
call TEqual(len(s:err), 1, 'one VCS error')
call TEqual([bufname(get(s:err, 0, {'bufnr': 0}).bufnr)->fnamemodify(':t'), get(s:err, 0, {'lnum': 0}).lnum],
      \ ['m_leaf.sv', 5], 'error points at m_leaf.sv:5')
call TTrue(getwininfo()->filter('v:val.quickfix')->len() == 1, 'quickfix window opened')

function! s:check_preview(item, raw) abort
  let l:win = win_getid()
  copen
  call cursor(index(getqflist(), a:item) + 1, 1)
  normal p
  let l:ids = filter(popup_list(), 'popup_getoptions(v:val).title =~# " / "')
  call TEqual(len(l:ids), 1, 'one preview')
  let l:lines = getbufline(winbufnr(l:ids[0]), 1, '$')
  call TMatch(l:lines[0], 'matches run input', 'real run hash')
  call TMatch(join(l:lines, "\n"), a:raw, 'raw tool message')
  call win_gotoid(l:win)
endfunction
call s:check_preview(s:err[0], 'Error-\[IND\]')

" Fix the error, rerun: lint warnings with locations.
call setline(5, '    assign o_b = i_a;')
silent write
Vcs
call TEqual(cavim#eda#wait('VCS', 300000), 0, 'VCS succeeds after the fix')
let s:items = getqflist()
call TNote('VCS: ' . cavim#eda#job_info('VCS').summary)
call TTrue(len(filter(copy(s:items), 'v:val.text =~# "^\\[UI\\] Unused input"')) == 1, 'unused input reported')
let s:w = filter(copy(s:items), 'v:val.text =~# "WMIA"')
call TEqual(len(s:w), 1, 'width mismatch reported')
cfirst
call TTrue(expand('%:t') =~# '^m_\(top\|leaf\)\.sv$' && line('.') > 1, ':cfirst jumps into the design')

" --- :SpyGlass ------------------------------------------------------------------
SpyGlass
call TTrue(cavim#eda#running('SpyGlass'), 'SpyGlass started in background')
let s:st = cavim#eda#wait('SpyGlass', 600000)
call TNote('SpyGlass exit ' . s:st . ': ' . get(cavim#eda#job_info('SpyGlass'), 'summary', ''))
let s:qf = getqflist({'title': 1, 'items': 1})
call TEqual(s:qf.title, 'SpyGlass run ' . cavim#eda#job_info('SpyGlass').id, 'SpyGlass results in quickfix (title names the run)')
let s:w240 = filter(copy(s:qf.items), 'v:val.text =~# "^\\[W240\\]"')
call TEqual(len(s:w240), 1, 'W240 unused input')
call TEqual([fnamemodify(bufname(get(s:w240, 0, {'bufnr': 0}).bufnr), ':p'), get(s:w240, 0, {'lnum': 0}).lnum],
      \ [s:dir . '/rtl/m_top.sv', 5], 'W240 resolves to the real file and line')
call TTrue(filereadable(get(cavim#eda#job_info('SpyGlass'), 'report', '')), 'report path recorded')

call s:check_preview(s:w240[0], 'W240 \+Warning')

" Loading the report again without running.
cexpr []
SpyGlassReport
call TEqual(len(getqflist()), len(s:qf.items), ':SpyGlassReport reloads the last report')

call TDone('test_eda_tools')

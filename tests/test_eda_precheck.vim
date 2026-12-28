" Before VCS / SpyGlass / Verdi run: unsaved buffers of the
" project (also ones in no window) are listed with top, filelist and config;
" save and run, run on the disk versions, or cancel.  A save that fails
" starts nothing; other projects' buffers are never saved.  A stand-in VCS
" copies the files it reads into its log, so the test sees which version ran.
execute 'source' fnameescape(expand('<sfile>:p:h') . '/lib.vim')

let s:dir = TCopyFixture('eda_proj')
let s:other = TCopyFixture('connect')
let s:fake = s:dir . '/fake-vcs.sh'
call writefile([
      \ '#!/bin/sh',
      \ 'log=""; fl=""; prev=""',
      \ 'for a in "$@"; do',
      \ '  [ "$prev" = "-l" ] && log="$a"',
      \ '  [ "$prev" = "-F" ] && fl="$a"',
      \ '  prev="$a"',
      \ 'done',
      \ 'd=$(dirname "$fl"); : > "$log"',
      \ 'for f in $(cat "$fl"); do cat "$d/$f" >> "$log"; done',
      \ 'grep -q undeclared_sig "$log" && exit 1',
      \ 'exit 0'], s:fake)
call setfperm(s:fake, 'rwxr-xr-x')
call cavim#config_set({'eda': {'vcs': s:fake, 'open_quickfix': 0}})
let s:leaf = s:dir . '/rtl/m_leaf.sv'
let s:top = s:dir . '/rtl/m_top.sv'
let s:leaf_disk = readfile(s:leaf)
let s:top_disk = readfile(s:top)

" This run's vcs.log (its own run directory).
function! s:log() abort
  return get(cavim#eda#job_info('VCS'), 'vcs_log', '/nonexistent')
endfunction

function! s:run_vcs() abort
  messages clear
  call cavim#eda#vcs('')
  return cavim#eda#running('VCS') || get(cavim#eda#job_info('VCS'), 'done', 0)
        \ ? cavim#eda#wait('VCS', 20000) : 'not started'
endfunction

" Unsaved: the fix in m_leaf.sv (shown) and a comment in m_top.sv (hidden);
" an unsaved file of another project.
execute 'edit' s:other . '/m_top.sv'
call append(0, '// other project, unsaved')
set hidden
execute 'edit' s:top
call append(0, '// background edit')
execute 'edit' s:leaf
call setline(5, '    assign o_b = i_a;')
call TTrue(&modified && getbufvar(bufnr(s:top), '&modified') && empty(win_findbuf(bufnr(s:top))),
      \ 'setup: m_leaf shown and m_top hidden, both unsaved')

" ---- cancel: nothing run, nothing saved ---------------------------------------
call cavim#config_set({'test_selects': [2]})
call TEqual(s:run_vcs(), 'not started', 'cancel: VCS not started')
call TEqual(cavim#eda#last_precheck().unsaved, [s:leaf, s:top],
      \ 'cancel: both project files listed, not the other project')
call TMatch(get(g:, 'cavim_last_select_prompt', ''), 'VCS: 2 unsaved project file(s)', 'cancel: asked')
let s:pv = join(getbufline(cavim#ui#find_buffer('CavimPreview'), 1, '$'), "\n")
call TMatch(s:pv, 'filelist\s\+\S*rtl/design\.f', 'preview shows the filelist')
call TMatch(s:pv, 'config\s\+\S*lazyverilog\.toml', 'preview shows the config')
call TMatch(s:pv, 'top\s\+(the tool finds it)', 'preview shows the top')
call TMatch(s:pv, 'm_top\.sv   (in no window)', 'preview marks the hidden buffer')
call TMatch(execute('messages'), 'VCS: cancelled, nothing run or saved', 'cancel: told')
call TEqual([readfile(s:leaf), readfile(s:top)], [s:leaf_disk, s:top_disk], 'cancel: disk unchanged')
call TTrue(&modified, 'cancel: buffer still unsaved')

" ---- disk versions: the old error runs, buffers stay unsaved -------------------
call cavim#config_set({'test_selects': [1]})
call TEqual(s:run_vcs(), 1, 'disk: VCS ran on the disk version (error kept)')
call TMatch(join(readfile(s:log()), "\n"), 'undeclared_sig', 'disk: the log has the disk text')
call TMatch(execute('messages'), 'runs on the files on disk; not in it: ', 'disk: told what was left out')
call TEqual([readfile(s:leaf), readfile(s:top)], [s:leaf_disk, s:top_disk], 'disk: disk unchanged')

" ---- save: both project files written, the other project's not -----------------
call cavim#config_set({'test_selects': [0]})
call TEqual(s:run_vcs(), 0, 'save: VCS ran on the saved fix')
call TTrue(join(readfile(s:log()), "\n") !~# 'undeclared_sig', 'save: the log has the fix')
call TMatch(join(readfile(s:top), "\n"), '// background edit', 'save: hidden m_top.sv written')
call TFalse(getbufvar(bufnr(s:leaf), '&modified') || getbufvar(bufnr(s:top), '&modified'), 'save: both saved')
call TTrue(getbufvar(bufnr(s:other . '/m_top.sv'), '&modified'), 'save: other project left unsaved')
call TTrue(join(readfile(s:other . '/m_top.sv'), "\n") !~# 'other project', 'save: other project not on disk')

" ---- nothing unsaved: no question ----------------------------------------------
call cavim#config_set({'test_selects': [2]})
call TEqual(s:run_vcs(), 0, 'clean: runs without asking')
call TEqual(g:cavim.test_selects, [2], 'clean: nothing asked')

" ---- a save that fails starts nothing -------------------------------------------
call setline(5, '    assign o_b = i_a & undeclared_sig;')
call setfperm(s:leaf, 'r--r--r--')
let s:runid = cavim#eda#job_info('VCS').id
call cavim#config_set({'test_selects': [0]})
sleep 1100m
call TEqual(s:run_vcs(), 0, 'read-only: wait returns the previous run')
call TEqual(cavim#eda#job_info('VCS').id, s:runid, 'read-only: VCS not started (no new run)')
call TMatch(execute('messages'), 'VCS not started; could not save:\_.*m_leaf\.sv: read-only', 'read-only: reported')
call TTrue(&modified, 'read-only: buffer keeps the change')
call setfperm(s:leaf, 'rw-r--r--')

" ---- eda.save_before_run = 'disk' / 'save' skip the question --------------------
call cavim#config_set({'eda': {'vcs': s:fake, 'open_quickfix': 0, 'save_before_run': 'disk'},
      \ 'test_selects': []})
call TEqual(s:run_vcs(), 0, 'option disk: runs the saved fix on disk without asking')
call TTrue(&modified, 'option disk: not saved')
call cavim#config_set({'eda': {'vcs': s:fake, 'open_quickfix': 0, 'save_before_run': 'save'}})
call TEqual(s:run_vcs(), 1, 'option save: saved and ran (the error is back)')
call TFalse(&modified, 'option save: saved')

call TDone('test_eda_precheck')

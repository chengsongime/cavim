" A project as companies lay it out (found on OpenC910): a licence comment and
" an environment variable in the filelist, paths relative to where the
" simulator runs, the macros in its first file, and -y library directories.
execute 'source' fnameescape(expand('<sfile>:p:h') . '/lib.vim')
set nomore columns=200
let s:dir = resolve(TCopyFixture('run_dir'))
let $CV_EXAMPLE_ROOT = s:dir
function! s:shown() abort
  return join(getbufline(cavim#ui#find_buffer('CavimPreview'), 1, '$'), "\n")
endfunction
function! s:index() abort
  for l:i in range(150)
    let l:r = cavim#lsp#execute('lazyverilog.instanceIndex', [cavim#lsp#buffer_uri(), ''])
    if l:r.ok && type(l:r.result) == v:t_dict && !get(l:r.result, 'parsing', 0)
      break
    endif
    sleep 100m
  endfor
  return [get(l:r.result, 'complete', 0), sort(map(copy(l:r.result.instances), 'v:val.hierarchical_path . ":" . v:val.modules[-1]'))]
endfunction

execute 'edit' s:dir . '/sim/tb/tb.v'
call TTrue(TWaitForServer(), 'server ready')
let s:want = [v:true, ['tb.u_top.u_buf:buf8', 'tb.u_top:top']]
call TEqual(s:index(), s:want, 'whole hierarchy: library module found, macro of the first file seen in a closed one')
CvProject
call TFalse(s:shown() =~# 'not found\|MISSING\|variable not set', 'nothing missing: ' . s:shown())
call TMatch(s:shown(), 'lib   1 files used   <- sim/cfg/flist/rtl.f', 'library directory reported')
call TMatch(s:shown(), 'run in \+.*sim/work', 'tools run in run_dir')

" ---- the tools run there ------------------------------------------------------------
let s:p = cavim#eda#project()
call TEqual([s:p.filelist_flag, s:p.run_dir, cavim#eda#cwd(s:p)], ['-f', s:dir . '/sim/work', s:dir . '/sim/work'], 'project')
let s:files = sort(map(keys(cavim#eda#project_files(s:p).files), 'v:val[len(s:dir) + 1 :]'))
call TEqual(s:files, ['lazyverilog.toml', 'rtl/config.h', 'rtl/top.v', 'sim/cfg/flist/rtl.f', 'sim/cfg/flist/sim.f', 'sim/tb/tb.v'],
      \ 'files the unsaved-changes check knows; none from the comment')
if executable('vcs')
  Vcs
  call TEqual(cavim#eda#wait('VCS', 90000), 0, 'VCS compiles it from there')
  call TMatch(system('cd ' . shellescape(s:dir . '/sim/work') . ' && ' . shellescape(s:p.workdir . '/vcs/simv')), 'RUN_DIR y=ff', 'and it simulates')
else
  call TNote('real VCS SKIPPED (no vcs)')
endif

" ---- without run_dir: guessed for the editor, and said ------------------------------------
CvProfile guess
call TEqual(s:index(), s:want, 'guessed: same hierarchy')
call TMatch(s:shown(), 'guessed: sim\>', 'the guess is reported')
unlet $CV_EXAMPLE_ROOT
CvProject
" (The server has its environment from when it started.)
call TFalse(has_key(cavim#eda#project(), 'run_dir'), 'tools: as before without run_dir')
call TDone('test_run_dir')

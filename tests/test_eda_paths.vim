" What the tools are given and what the checks before a run see: ${VAR} in the
" toml and the filelist, comments in the toml, and where the files of a log are
" when the tools run in [design] run_dir.
execute 'source' fnameescape(expand('<sfile>:p:h') . '/lib.vim')
set nomore hidden columns=200
let s:dir = resolve(TCopyFixture('eda_paths'))
let $CV_EDA_ROOT = s:dir
unlet! $CV_EDA_NOT_SET

" ---- cavim#eda#expand ------------------------------------------------------
call TEqual(map(['${CV_EDA_ROOT}/a.sv', '$CV_EDA_ROOT/a.sv', 'x${CV_EDA_ROOT}y', '~/a.sv', '~', 'a~b', 'rtl/{a}[0].sv',
      \ '${CV_EDA_NOT_SET}/a', '$CV_EDA_NOT_SET/a', 'a$', '${open'], 'cavim#eda#expand(v:val)'),
      \ [s:dir . '/a.sv', s:dir . '/a.sv', 'x' . s:dir . 'y', $HOME . '/a.sv', $HOME, 'a~b', 'rtl/{a}[0].sv',
      \ '${CV_EDA_NOT_SET}/a', '$CV_EDA_NOT_SET/a', 'a$', '${open'], 'variables and ~; the rest as written')

" ---- the toml: comments with quotes, brackets and apostrophes ------------------
let s:d = cavim#eda#read_design(s:dir . '/lazyverilog.toml')
call TEqual(s:d.define, ['SYN', 'W=8', 'NAME="a#b"'], 'no macro out of a comment, none lost')
call TEqual([s:d.vcode, s:d.top], ['${CV_EDA_ROOT}/flist/files.f', 'top'], 'strings before a comment')
let s:d = cavim#eda#read_design(s:dir . '/inline/lazyverilog.toml')
call TEqual(s:d.vcode, ['../rtl/top.sv', '../rtl/leaf.sv', '../lib/cell.sv'], 'inline filelist')
call TEqual(s:d.define, ['SYN'], 'single line')

" ---- the filelist, and unsaved files of it -----------------------------------------
let s:fake = s:dir . '/fake-vcs.sh'
call writefile(['#!/bin/sh', 'prev=""',
      \ 'for a in "$@"; do [ "$prev" = "-l" ] && log="$a"; prev="$a"; done',
      \ 'cp "$CV_FAKE_LOG" "$log"', 'exit 1'], s:fake)
call setfperm(s:fake, 'rwxr-xr-x')
call cavim#config_set({'eda': {'vcs': s:fake, 'open_quickfix': 0}})
execute 'edit' s:dir . '/rtl/top.sv'
let s:p = cavim#eda#project()
call TEqual(s:p.filelist, s:dir . '/flist/files.f', 'vcode with a variable')
" No shell for an entry: a long list took 6 s with one each.
let s:shell = &shell
let &shell = s:dir . '/no-shell'
let s:pf = cavim#eda#project_files(s:p)
let &shell = s:shell
call TEqual(sort(keys(s:pf.files)), sort([s:dir . '/lazyverilog.toml', s:dir . '/flist/files.f', s:dir . '/rtl/top.sv',
      \ s:dir . '/rtl/leaf.sv', s:dir . '/lib/cell.sv', s:dir . '/flist/${CV_EDA_NOT_SET}/absent.sv']), 'files of the project')
call TEqual(s:pf.dirs, [s:dir . '/inc'], 'include directory')
call setline(2, '  syntax error')
execute 'edit' s:dir . '/lib/cell.sv'
call append(0, '// unsaved')
call cavim#config_set({'test_selects': [2]})
call TEqual(cavim#eda#vcs(''), 0, 'asked, cancelled')
call TEqual(cavim#eda#last_precheck().unsaved, [s:dir . '/lib/cell.sv', s:dir . '/rtl/top.sv'], 'both unsaved files found')
" Only the entry is a pattern, not the name of the directory it is in.
let s:odd = s:dir . '/p[1]'
call mkdir(s:odd . '/rtl/sub.sv', 'p')
call writefile(['[design]', 'vcode = "files.f"'], s:odd . '/lazyverilog.toml')
call writefile(['rtl/*.sv', 'rtl/t[0].sv', 'absent.sv'], s:odd . '/files.f')
call writefile(['module a; endmodule'], s:odd . '/rtl/a.sv')
call TEqual(sort(map(keys(cavim#eda#project_files(cavim#eda#project(s:odd . '/x.sv')).files), 'v:val[len(s:odd) + 1 :]')),
      \ ['absent.sv', 'files.f', 'lazyverilog.toml', 'rtl/a.sv', 'rtl/t[0].sv'], 'patterns')
" Saved with the run, the filelist too: the record is of what was saved.
execute 'edit' s:dir . '/flist/files.f'
call append(0, '$CV_EDA_ROOT/rtl/top.sv')
call setline(3, '// leaf.sv left out')
call cavim#config_set({'test_selects': [0]})
let $CV_FAKE_LOG = TTestdata('eda_logs/vcs_error.log')
call TEqual(cavim#eda#vcs(''), 1, 'saved and started')
call cavim#eda#wait('VCS', 20000)
let s:files = json_decode(readfile(cavim#eda#job_info('VCS').run.dir . '/run.json')[0]).files
call TFalse(has_key(s:files, s:dir . '/rtl/leaf.sv'), 'record: the filelist as saved')
call TEqual(get(s:files, s:dir . '/rtl/top.sv', {})->get('sha256', ''),
      \ sha256(join(readfile(s:dir . '/rtl/top.sv', 'b'), "\n")), 'record: hash of a ${VAR} entry')

" ---- run_dir: the paths of a log ----------------------------------------------------------
let s:run = s:dir . '/run'
execute 'edit' s:run . '/x.sv'
function! s:files() abort
  return map(filter(getqflist(), 'v:val.bufnr > 0'), 'fnamemodify(bufname(v:val.bufnr), ":p")')
endfunction
let $CV_FAKE_LOG = s:run . '/plain.log'
call writefile(readfile(s:run . '/sim/work/log/lib_first.log')[5 :], $CV_FAKE_LOG)
Vcs
call cavim#eda#wait('VCS', 20000)
call TEqual(s:files(), [s:dir . '/rtl/top.sv'], ':Vcs: the real file')
cexpr []
VcsLog
call TEqual(s:files(), [s:dir . '/rtl/top.sv'], ':VcsLog of that run: the same')
" A log of the company's own flow, with a library cell in front.
execute 'VcsLog' s:run . '/sim/work/log/lib_first.log'
call TEqual(s:files(), [s:dir . '/rtl/top.sv', '/cad/lib/lib.v'], 'log with an absolute path first')
" The same log somewhere else: only run_dir tells where the paths start, and
" its first message is about a file that is gone.
call mkdir(s:dir . '/mail/in', 'p')
call writefile(['Warning-[TMR] Text', 'gen/gone.sv, 3', ''] + readfile(s:run . '/sim/work/log/lib_first.log'), s:dir . '/mail/in/a.log')
execute 'VcsLog' s:dir . '/mail/in/a.log'
call TEqual(s:files(), [s:dir . '/rtl/top.sv', s:run . '/sim/work/gen/gone.sv', '/cad/lib/lib.v'], 'log outside run_dir')
unlet $CV_EDA_ROOT $CV_FAKE_LOG

" ---- the work directory while the server makes the one above it -----------------------
" Vim's mkdir(…, 'p') fails with E739 then.  Another Vim makes the same directories;
" the one behind catches up, so they do meet.
let s:many = s:dir . '/many'
call mkdir(s:many)
call writefile(['for i in range(2000)', '  silent! call mkdir($CV_MANY . "/" . i . "/a/b/c", "p")', 'endfor', 'qall!'], s:dir . '/other.vim')
let $CV_MANY = s:many
let s:other = job_start([v:progpath, '-Nu', 'NONE', '-i', 'NONE', '-es', '-S', s:dir . '/other.vim'], {'in_io': 'null'})
for s:i in range(400)
  if isdirectory(s:many . '/0')
    break
  endif
  sleep 25m
endfor
let s:failed = 0
for s:i in range(2000)
  try
    call cavim#eda#make_dir(s:many . '/' . s:i . '/a/b/c')
  catch
    let s:failed += 1
  endtry
endfor
call TEqual(s:failed, 0, 'made, whoever else makes a part of it')
call TEqual(len(filter(range(2000), 'isdirectory(s:many . "/" . v:val . "/a/b/c")')), 2000, 'all of them')
call writefile([], s:many . '/file')
let s:error = ''
try
  call cavim#eda#make_dir(s:many . '/file/x')
catch
  let s:error = v:exception
endtry
call TMatch(s:error, 'E739', 'one that cannot be made is still an error')
call job_stop(s:other)
unlet $CV_MANY
call TDone('test_eda_paths')

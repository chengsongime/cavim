" scripts/run-tests.sh keeps its results in a directory of the user, so that a
" second person can run it on the same machine; old runs are pruned.
execute 'source' fnameescape(expand('<sfile>:p:h') . '/lib.vim')
let s:tmp = tempname()
call mkdir(s:tmp, 'p')
let s:base = s:tmp . '/cavim-tests-' . trim(system('id -u'))

" A directory of somebody else with the old fixed name must not matter.
call mkdir(s:tmp . '/cavim-tests', 'p')
call mkdir(s:base . '/run.oldold', 'p')
call mkdir(s:base . '/keep.oldold', 'p')
call system(printf('touch -d "5 days ago" %s/run.oldold %s/keep.oldold && chmod 500 %s/cavim-tests', s:base, s:base, s:tmp))
function! s:run() abort
  let l:out = system(printf('env -u CAVIM_TEST_SCRATCH -u CAVIM_TEST_RESULT -u MAKEFLAGS TMPDIR=%s bash %s no_such_test 2>&1',
        \ shellescape(s:tmp), shellescape(g:cv_root . '/scripts/run-tests.sh')))
  return [v:shell_error, l:out]
endfunction
let [s:rc, s:out] = s:run()
call TEqual(s:rc, 0, 'runs: ' . s:out)
call TMatch(s:out, 'results: ' . s:base . '/run-\w\{6}', 'results are below the user''s own directory')
call TEqual(getfperm(s:base), 'rwx------', 'nobody else can read it')
call TTrue(!isdirectory(s:base . '/run.oldold'), 'an old run is pruned')
call TTrue(isdirectory(s:base . '/keep.oldold'), 'another name stays')

" In memory while the tests run, on the disk afterwards.
let $CV_TEST_RAM = '1'
let [s:rc, s:out] = s:run()
unlet $CV_TEST_RAM
call TEqual(s:rc, 0, 'in memory: runs')
let s:kept = matchstr(s:out, 'results: \zs[^ \n]*')
call TTrue(s:kept =~# '^' . s:base . '/run-' && isdirectory(s:kept), 'in memory: kept on the disk: ' . string([s:kept, s:base, isdirectory(s:kept)]))
call TTrue(s:out !~# 'no 4 GB\|was not moved', 'in memory: and it was there')

" In the offline bundle the fixtures are one file, unpacked for the run.
let s:tree = s:tmp . '/tree'
call mkdir(s:tree . '/tests', 'p')
call mkdir(s:tree . '/scripts')
call mkdir(s:tmp . '/fix/testdata/one', 'p')
call writefile(['module packed; endmodule'], s:tmp . '/fix/testdata/one/a.sv')
for s:f in ['scripts/run-tests.sh', 'tests/lib.vim', 'tests/minimal.vim', 'tests/run.vim']
  call writefile(readfile(g:cv_root . '/' . s:f), s:tree . '/' . s:f)
endfor
for s:f in ['plugin', 'autoload']
  call system(printf('ln -s %s %s', shellescape(g:cv_root . '/' . s:f), s:tree))
endfor
call writefile(['execute "source" fnameescape(expand("<sfile>:p:h") . "/lib.vim")',
      \ "call TEqual(readfile(TTestdata('one', 'a.sv')), ['module packed; endmodule'], 'the fixture')",
      \ "call TEqual(readfile(TCopyFixture('one') . '/a.sv'), ['module packed; endmodule'], 'a copy of it')",
      \ "call TDone('test_packed')"], s:tree . '/tests/test_packed.vim')
function! s:packed() abort
  let l:out = system(printf('env -u CAVIM_TEST_SCRATCH -u CAVIM_TEST_RESULT -u MAKEFLAGS CAVIM_TESTDATA=/nowhere TMPDIR=%s CV_VIM=%s bash %s/scripts/run-tests.sh test_packed 2>&1',
        \ s:tmp, shellescape(v:progpath), s:tree))
  return [v:shell_error, l:out]
endfunction
call system(printf('tar -C %s/fix -czf %s/testdata.tar.gz testdata', s:tmp, s:tree))
let [s:rc, s:out] = s:packed()
call TEqual(s:rc, 0, 'fixtures in one file: ' . s:out)
call TMatch(s:out, 'PASS  test_packed', 'fixtures in one file: the test ran')
call writefile(['no archive'], s:tree . '/testdata.tar.gz')
let [s:rc, s:out] = s:packed()
call TEqual(s:rc, 1, 'fixtures that cannot be unpacked: stops')
call TMatch(s:out, 'testdata.tar.gz cannot be unpacked', 'and says so')
call mkdir(s:tree . '/testdata/one', 'p')
call writefile(['module packed; endmodule'], s:tree . '/testdata/one/a.sv')
call TEqual(s:packed()[0], 0, 'a directory of fixtures comes first')

" A temporary directory that is not there yet is made, as before.
let s:out = system(printf('env -u CAVIM_TEST_SCRATCH -u CAVIM_TEST_RESULT TMPDIR=%s/new/tmp bash %s no_such_test 2>&1', s:tmp, shellescape(g:cv_root . '/scripts/run-tests.sh')))
call TEqual(v:shell_error, 0, 'a new TMPDIR: ' . s:out)
call TEqual(map(glob(s:tmp . '/new/tmp/*', 0, 1), 'getfperm(v:val)'), ['rwx------'], 'a new TMPDIR: the directory in it is private')

" A link that somebody else could have put there is not followed.
call rename(s:base, s:base . '.was')
call mkdir(s:tmp . '/else')
call system(printf('ln -s %s/else %s', s:tmp, s:base))
let [s:rc, s:out] = s:run()
call TEqual(s:rc, 1, 'a link: stops')
call TMatch(s:out, 'is not a directory of this user', 'a link: says why')
call TEqual(readdir(s:tmp . '/else'), [], 'a link: nothing written through it')

" An error that nobody catches fails the test, also in a function that goes on
" after it; one after :silent! or inside :try does not.
function! s:one(lines) abort
  let l:file = s:tmp . '/test_one.vim'
  call writefile(['execute "source" fnameescape(g:cv_root . "/tests/lib.vim")'] + a:lines + ["call TDone('test_one')"], l:file)
  call system(printf('CV_TEST_FILE=%s CAVIM_TEST_RESULT=%s.result %s -Nu %s -c %s </dev/null >/dev/null 2>&1', shellescape(l:file), shellescape(l:file),
        \ shellescape(v:progpath), shellescape(g:cv_root . '/tests/minimal.vim'), shellescape('source ' . g:cv_root . '/tests/run.vim')))
  return [v:shell_error, join(readfile(l:file . '.result'), "\n")]
endfunction
call TEqual(s:one(["call TTrue(1, 'a')", 'silent! call s:none()', 'try | call s:none() | catch | endtry']), [0, 'test_one: 1 passed, 0 failed'], 'a test that passes')
let [s:rc, s:out] = s:one(["call TTrue(1, 'a')", "call TEqual(s:none, 1, 'b')", "call TTrue(1, 'c')"])
call TEqual(s:rc, 1, 'an error in the arguments of an assertion')
call TMatch(s:out, '1 passed, 1 failed\_.*stopped at an error: .*E121.*test_one\.vim', 'and where it is')
let [s:rc, s:out] = s:one(['function! s:f()', '  call s:none()', '  return 1', 'endfunction', "call TTrue(s:f(), 'a')"])
call TEqual(s:rc, 1, 'an error in a function')

" In a Chinese locale that is not UTF-8 Vim starts with another 'encoding'; the
" tests run in the bundle's, utf-8.
call writefile(['execute "source" fnameescape(g:cv_root . "/tests/lib.vim")',
      \ "call TEqual(&encoding, 'utf-8', 'encoding')", "call TTrue(exists('*lsp#options#OptionsGet'), 'the LSP client loads')",
      \ "call TDone('test_one')"], s:tmp . '/test_enc.vim')
for s:enc in ['cp936', 'euc-cn', 'latin1']
  call writefile(['no result'], s:tmp . '/enc.result')
  call system(printf('CV_TEST_FILE=%s/test_enc.vim CAVIM_TEST_RESULT=%s/enc.result %s --cmd %s -Nu %s -c %s </dev/null >/dev/null 2>&1',
        \ s:tmp, s:tmp, shellescape(v:progpath), shellescape('set encoding=' . s:enc),
        \ shellescape(g:cv_root . '/tests/minimal.vim'), shellescape('source ' . g:cv_root . '/tests/run.vim')))
  call TEqual([v:shell_error, readfile(s:tmp . '/enc.result')], [0, ['test_one: 2 passed, 0 failed']], 'started with encoding=' . s:enc)
endfor

" Nothing of whoever runs the tests is loaded: not their plugins, not their packages.
let s:dirs = map(['~/.vim', '~/.config/vim'], 'expand(v:val)') + (empty($XDG_CONFIG_HOME) ? [] : [$XDG_CONFIG_HOME . '/vim'])
let s:dirs += map(copy(s:dirs), 'v:val . "/after"')
call TEqual(filter(split(&runtimepath, ','), 'index(s:dirs, v:val) >= 0'), [], 'runtimepath without ~/.vim')
call TTrue(index(split(&runtimepath, ','), $VIMRUNTIME) > 0, 'and with the files of Vim')
call TEqual(filter(split(&packpath, ','), 'index(s:dirs, v:val) >= 0'), [], 'packpath without ~/.vim')
call TEqual(&shell, '/bin/bash', 'the shell that the tests write commands for')
" cavim-selftest: the packages of the bundle.
let s:wrapper = g:cv_root . '/scripts/el7/bundle/libexec/cavim-selftest'
let s:wrapper = filereadable(s:wrapper) ? s:wrapper : exepath('cavim-selftest')
let s:plug = s:tmp . '/b/vim/share/vim/vimfiles/pack/cavim/start/cavim/scripts'
call mkdir(s:plug, 'p')
call mkdir(s:tmp . '/b/bin')
call writefile(readfile(s:wrapper), s:tmp . '/b/bin/cavim-selftest')
call writefile(['echo "$CAVIM_PACKPATH $1"', 'echo "$CAVIM_TEST_NO_EDA $CV_TEST_TIMEOUT"'], s:plug . '/run-tests.sh')
call TEqual(systemlist('env -u CV_TEST_TIMEOUT -u CAVIM_TEST_NO_EDA sh ' . s:tmp . '/b/bin/cavim-selftest nav'), [resolve(s:tmp) . '/b/vim/share/vim/vimfiles nav', '1 600'],
      \ 'cavim-selftest: packages, no real EDA tools, more time')
call TEqual(systemlist('env -u CV_TEST_TIMEOUT -u CAVIM_TEST_NO_EDA sh ' . s:tmp . '/b/bin/cavim-selftest --eda nav'), [resolve(s:tmp) . '/b/vim/share/vim/vimfiles nav', ' 600'],
      \ 'cavim-selftest --eda: with them')
let $CAVIM_TEST_NO_EDA = '1'
call TEqual(TTool('sh'), 0, 'a tool that is not to be run')
let $CAVIM_TEST_NO_EDA = ''
call TEqual([TTool('sh'), TTool('no_such_tool')], [1, 0], 'one that is')

" A Vim that cannot start: says so once, and runs no test.
function! s:with(script) abort
  call writefile(['#!/bin/sh'] + a:script, s:tmp . '/vim')
  call setfperm(s:tmp . '/vim', 'rwx------')
  let l:out = system(printf('env -u CAVIM_TEST_SCRATCH -u CAVIM_TEST_RESULT CV_TEST_TIMEOUT=1 TMPDIR=%s/new CV_VIM=%s/vim bash %s test_run_tests 2>&1',
        \ s:tmp, s:tmp, shellescape(g:cv_root . '/scripts/run-tests.sh')))
  return [v:shell_error, l:out]
endfunction
let [s:rc, s:out] = s:with(['echo "vim: error while loading shared libraries: libx.so.5" >&2', 'exit 127'])
call TEqual(s:rc, 1, 'Vim does not start: fails')
call TMatch(s:out, 'Vim does not start, so no test was run:\_s*vim: error while loading shared libraries: libx.so.5', 'and says why')
call TTrue(s:out !~# 'FAIL', 'no list of failed tests')
" One that stops before the test can write its result: Vim's own error is shown.
let [s:rc, s:out] = s:with(['[ "$1" = --version ] && exit 0', 'echo "line  142:"', 'echo "E696: Missing comma in List"', 'exit 1'])
call TEqual(s:rc, 1, 'Vim stops early: fails')
call TMatch(s:out, 'FAIL  test_run_tests  (rc=1)\_s*line  142:\_s*E696: Missing comma', 'and shows the error')
call TMatch(s:out, 'failed: test_run_tests\n  run_tests: E696: Missing comma in List\n', 'and one short line at the end')
let [s:rc, s:out] = s:with(['[ "$1" = --version ] && exit 0', 'exec sleep 20'])
call TMatch(s:out, 'FAIL  test_run_tests  (stopped after 1 s, rc=124)', 'too slow: says so')
call TMatch(s:out, '\n  run_tests: stopped after 1 s\n', 'at the end too')
call TDone('test_run_tests')

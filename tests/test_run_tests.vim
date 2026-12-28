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
call TMatch(s:out, 'results: ' . s:base . '/run\.', 'results are below the user''s own directory')
call TEqual(getfperm(s:base), 'rwx------', 'nobody else can read it')
call TTrue(!isdirectory(s:base . '/run.oldold'), 'an old run is pruned')
call TTrue(isdirectory(s:base . '/keep.oldold'), 'another name stays')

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
call TDone('test_run_tests')

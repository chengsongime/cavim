" scripts/extras/fetch.sh: the one download, cache and
" SHA-256 check that fetch-extras.sh and make-bundle.sh share.  A file in the
" cache with the right checksum is used without the network; a missing or
" corrupt one is downloaded and checked before it replaces the cache entry; a
" wrong checksum or a failed download stops and leaves the entry as it was.
execute 'source' fnameescape(expand('<sfile>:p:h') . '/lib.vim')

let s:lib = g:cv_root . '/scripts/extras/fetch.sh'
call TTrue(filereadable(s:lib), 'fetch.sh exists')
let s:d = tempname()
call mkdir(s:d . '/cache', 'p')
call writefile(['pinned payload'], s:d . '/good.txt')
call writefile(['something else'], s:d . '/evil.txt')
let s:sha = matchstr(system('sha256sum ' . shellescape(s:d . '/good.txt')), '^\x\+')
call TEqual(len(s:sha), 64, 'sha256 of the pinned file')
let s:dst = s:d . '/cache/tool.tgz'

" [exit code, stdout, stderr] of cv_fetch url dst sha.
function! s:fetch(url, sha) abort
  let l:cmd = printf('bash -c %s _ %s %s %s %s 2>%s', shellescape('. "$1"; cv_fetch "$2" "$3" "$4"'),
        \ shellescape(s:lib), shellescape(a:url), shellescape(s:dst), shellescape(a:sha),
        \ shellescape(s:d . '/err'))
  let l:out = system(l:cmd)
  return [v:shell_error, l:out, join(readfile(s:d . '/err'), "\n")]
endfunction
function! s:url(name) abort
  return 'file://' . s:d . '/' . a:name
endfunction

if !executable('curl') || !executable('sha256sum')
  call TNote('fetch: SKIPPED (no curl or sha256sum)')
  call TDone('test_fetch')
endif

" ---- not cached: downloaded and checked ------------------------------------------
let [s:rc, s:out, s:err] = s:fetch(s:url('good.txt'), s:sha)
call TEqual(s:rc, 0, 'download: ok (' . s:err . ')')
call TMatch(s:out, 'download tool\.tgz', 'download: said so')
call TEqual(readfile(s:dst), ['pinned payload'], 'download: in the cache')

" ---- cached: no network --------------------------------------------------------------
let [s:rc, s:out, s:err] = s:fetch(s:url('missing.txt'), s:sha)
call TEqual(s:rc, 0, 'cache hit: ok without the URL (' . s:err . ')')
call TMatch(s:out, 'cached tool\.tgz', 'cache hit: said so')
call TTrue(s:out !~# 'download', 'cache hit: nothing downloaded')

" ---- a corrupt cache entry is fetched again ------------------------------------------
call writefile(['truncated'], s:dst)
let [s:rc, s:out, s:err] = s:fetch(s:url('good.txt'), s:sha)
call TEqual(s:rc, 0, 'corrupt cache: ok (' . s:err . ')')
call TMatch(s:out, 'download tool\.tgz', 'corrupt cache: downloaded again')
call TEqual(readfile(s:dst), ['pinned payload'], 'corrupt cache: replaced')

" ---- wrong checksum: stops, the entry stays as it was -----------------------------------
call writefile(['truncated'], s:dst)
let [s:rc, s:out, s:err] = s:fetch(s:url('evil.txt'), s:sha)
call TEqual(s:rc, 1, 'mismatch: fails')
call TMatch(s:err, 'sha256 mismatch: tool\.tgz from file://\S*/evil\.txt (expected ' . s:sha . ', got \x\{64})',
      \ 'mismatch: names the file, both checksums')
call TEqual(readfile(s:dst), ['truncated'], 'mismatch: the bad download did not become the entry')
call TFalse(filereadable(s:dst) && readfile(s:dst) ==# ['something else'], 'mismatch: not used')

" ---- download fails: stops, the entry stays as it was -----------------------------------
let [s:rc, s:out, s:err] = s:fetch(s:url('missing.txt'), s:sha)
call TEqual(s:rc, 1, 'failed download: fails')
call TMatch(s:err, 'download failed: file://\S*/missing\.txt', 'failed download: said so')
call TEqual(readfile(s:dst), ['truncated'], 'failed download: entry unchanged')

" ---- both build scripts use it and keep no download code of their own ----------------------
" (scripts/el7 is not shipped: an installed bundle has only the first.)
for s:f in ['scripts/fetch-extras.sh'] + (isdirectory(g:cv_root . '/scripts/el7') ? ['scripts/el7/make-bundle.sh'] : [])
  let s:text = join(readfile(g:cv_root . '/' . s:f), "\n")
  call TMatch(s:text, '\n\. "$ROOT/scripts/extras/fetch\.sh"', s:f . ': sources fetch.sh')
  call TMatch(s:text, 'cv_fetch ', s:f . ': calls cv_fetch')
  " (make-bundle.sh still checks the server binaries against build-info.txt.)
  call TTrue(s:text !~# 'curl \|\.part\>\|sha256 mismatch', s:f . ': no download or cache-check code of its own')
endfor

call TDone('test_fetch')

" scripts/el7/sanitize.sh: the build VM's home is replaced in text and binary
" files without moving a byte, and a private word that is left stops the bundle
" without being printed.  Only in the source tree (scripts/el7 is not shipped).
execute 'source' fnameescape(expand('<sfile>:p:h') . '/lib.vim')

let s:sh = g:cv_root . '/scripts/el7/sanitize.sh'
let s:d = tempname()
call mkdir(s:d . '/b/sub dir', 'p')
let s:words = s:d . '/words.txt'
let s:vm = 'bldr'
let s:build = 'old-work/cvbuild'
let s:pairs = ['/home/' . s:vm . ' => /home/user', '/home/user/' . s:build . ' => /home/user/vim-work/cvbuild']
call writefile(['Secret-Host', '', '00:11:22:33:44:55', 'old-work'] + s:pairs, s:words)

" [exit code, output] of sanitize.sh args.
function! s:run(args) abort
  let l:out = system(printf('CV_PRIVATE_WORDS=%s HOME=%s bash %s %s 2>&1',
        \ shellescape(s:words), shellescape('/home/builder7'), shellescape(s:sh), a:args))
  return [v:shell_error, l:out]
endfunction
let s:b = shellescape(s:d . '/b')

call writefile(['at /home/' . s:vm . '/work/a.sv', 'plain /home/' . s:vm . 'el/x'], s:d . '/b/sub dir/log.txt')
call writefile(0z00FF00 + str2blob(['-I/home/' . s:vm . '/inc']) + 0z0001, s:d . '/b/tool', 'b')
let s:size = getfsize(s:d . '/b/tool')

let [s:rc, s:out] = s:run('--check ' . s:b)
call TEqual(s:rc, 1, 'check: the home of the VM is private')
call TMatch(s:out, 'private data in sub dir/log\.txt', 'check: names the text file')
call TMatch(s:out, 'private data in tool', 'check: names the binary file')
call TMatch(readfile(s:d . '/b/sub dir/log.txt')[0], '/home/' . s:vm . '/', 'check: changes nothing')

let [s:rc, s:out] = s:run(s:b)
call TEqual(s:rc, 0, 'sanitize: ok (' . s:out . ')')
call TEqual(readfile(s:d . '/b/sub dir/log.txt'), ['at /home/user/work/a.sv', 'plain /home/' . s:vm . 'el/x'], 'text: replaced, longer names stay')
call TEqual(readblob(s:d . '/b/tool'), 0z00FF00 + str2blob(['-I/home/user/inc']) + 0z0001, 'binary: replaced')
call TEqual(getfsize(s:d . '/b/tool'), s:size, 'binary: same size')

for [s:text, s:what] in [['from secret-host', 'word of the list, any case'], ['mac 00:11:22:33:44:55', 'second word'],
      \ ['/home/builder7/src', 'home of the builder']]
  call writefile([s:text], s:d . '/b/left.txt')
  let [s:rc, s:out] = s:run(s:b)
  call TEqual(s:rc, 1, s:what . ': stops')
  call TMatch(s:out, 'private data in left\.txt', s:what . ': names the file')
  call TTrue(stridx(s:out, s:text) < 0, s:what . ': is not printed')
endfor
" What EDA tools print at the head of their logs.  (Put together here: this file
" is in the public source tree, which is checked as well.)
for s:text in ['confidential and PROPRIETARY to ' . 'Synopsys, Inc.', 'https://solvnetplus.' . 'synopsys.com/x',
      \ 'All other use, ' . 'reproduction, or', 'Chronologic ' . 'VCS (TM)', 'Version T-' . '2022.06_Full64 -- Fri',
      \ 'tested with T-' . '2022.06-SP1.']
  call writefile([s:text], s:d . '/b/left.txt')
  let [s:rc, s:out] = s:run('--check ' . s:b)
  call TEqual(s:rc, 1, s:text . ': stops')
  call TMatch(s:out, 'private data in left\.txt', s:text . ': names the file')
endfor
" A home directory without anything behind it.
for s:text in ['HOME=/home/' . s:vm, 'cd "/home/' . s:vm . '"', 'HOME=/home/builder7']
  call writefile([s:text], s:d . '/b/left.txt')
  call TEqual(s:run('--check ' . s:b)[0], 1, s:text . ': stops')
endfor
call writefile(['nothing'], s:d . '/b/left.txt')
call TEqual(s:run('--check ' . s:b)[0], 0, 'clean again')

" The directory that Vim was built in, in the build VM: replaced like the home.
call writefile(0z00 + str2blob(['-L/home/' . s:vm . '/' . s:build . '/usr -I/home/' . s:vm . '/' . s:build . 'er/x']) + 0z01, s:d . '/b/vim', 'b')
let s:size = getfsize(s:d . '/b/vim')
let [s:rc, s:out] = s:run(s:b)
call TEqual(readblob(s:d . '/b/vim'), 0z00 + str2blob(['-L/home/user/vim-work/cvbuild/usr -I/home/user/' . s:build . 'er/x']) + 0z01, 'build directory: replaced, a longer name stays')
call TEqual(getfsize(s:d . '/b/vim'), s:size, 'build directory: same size')
call TEqual(s:rc, 1, 'and what stays is found')
call writefile(0z00 + str2blob(['-L/home/' . s:vm . '/' . s:build . '/usr']) + 0z01, s:d . '/b/vim', 'b')
call TEqual(s:run(s:b)[0], 0, 'build directory: clean after that')

" The names of files and directories, and where links lead.
for [s:make, s:where, s:what] in [
      \ ['touch ' . s:b . '/a-Secret-Host.log', 'name a-\*\*\*\.log', 'name of a file'],
      \ ['mkdir ' . s:b . '/Secret-Host', 'name \*\*\*', 'name of a directory'],
      \ ['ln -s ../secret-host/x ' . s:b . '/link', 'target of the link link', 'target of a link'],
      \ ['ln -s /home/builder7 ' . s:b . '/link', 'target of the link link', 'link to the home itself']]
  call system(s:make)
  let [s:rc, s:out] = s:run('--check ' . s:b)
  call TEqual(s:rc, 1, s:what . ': stops')
  call TMatch(s:out, 'private data in the ' . s:where, s:what . ': says where')
  call TTrue(s:out !~? 'secret-host\|builder7', s:what . ': the word is not printed')
  call map(['a-Secret-Host.log', 'Secret-Host', 'link'], 'delete(s:d . "/b/" . v:val, "rf")')
endfor
call TEqual(s:run('--check ' . s:b)[0], 0, 'clean without them')

" A tarball: the entries belong to nobody, and what is in it is looked at too.
function! s:tar(how) abort
  call system(printf('tar -C %s %s -czf %s b', shellescape(s:d), a:how, shellescape(s:d . '/b.tar.gz')))
  return s:run('--check ' . shellescape(s:d . '/b.tar.gz'))
endfunction
let s:nobody = '--owner=0 --group=0 --numeric-owner'
let [s:rc, s:out] = s:tar(s:nobody)
call TEqual(s:rc, 0, 'tarball: ok (' . s:out . ')')
for [s:how, s:what] in [['--owner=builder:1234 --group=0', 'owner'], ['--owner=0 --group=team:1234', 'group'], ['--owner=builder:0 --group=0', 'name with number 0']]
  let [s:rc, s:out] = s:tar(s:how)
  call TEqual(s:rc, 1, 'tarball, ' . s:what . ': stops')
  call TMatch(s:out, 'the owner is not 0/0: b/tool', 'tarball, ' . s:what . ': names the entry')
endfor
for [s:make, s:where] in [['echo from secret-host > ' . s:b . '/left.txt', 'in b/left\.txt'], ['ln -s /home/builder7/x ' . s:b . '/link', 'in the target of the link b/link'],
      \ ['touch ' . s:b . '/secret-host', 'in the name b/\*\*\*']]
  call system(s:make)
  let [s:rc, s:out] = s:tar(s:nobody)
  call TEqual(s:rc, 1, 'tarball: stops, private data ' . s:where)
  call TMatch(s:out, 'private data ' . s:where, 'tarball: private data ' . s:where)
  call writefile(['nothing'], s:d . '/b/left.txt')
  call map(['secret-host', 'link'], 'delete(s:d . "/b/" . v:val)')
endfor
call TEqual(s:run(shellescape(s:d . '/b.tar.gz'))[0], 2, 'a tarball is only looked at')

" A tarball in the bundle (the fixtures of the tests), and in the tarball of it.
call mkdir(s:d . '/in/testdata', 'p')
for [s:who, s:text, s:want] in [[s:nobody, 'nothing', 'sanitize: ok'], [s:nobody, 'from secret-host', 'private data in \(b/\)\?testdata\.tar\.gz/testdata/a\.sv'],
      \ ['--owner=builder:1234 --group=0', 'nothing', 'the owner is not 0/0: \(b/\)\?testdata\.tar\.gz/testdata/a\.sv']]
  call writefile([s:text], s:d . '/in/testdata/a.sv')
  call system(printf('tar -C %s %s -czf %s testdata', shellescape(s:d . '/in'), s:who, s:d . '/b/testdata.tar.gz'))
  for [s:rc, s:out] in [s:run('--check ' . s:b), s:tar(s:nobody)]
    call TEqual(s:rc, s:want =~# 'ok$' ? 0 : 1, 'tarball inside: ' . s:want)
    call TMatch(s:out, s:want, 'tarball inside: says ' . s:want)
  endfor
endfor
call delete(s:d . '/b/testdata.tar.gz')

" This check and its test hold none of the words themselves.
call mkdir(s:d . '/self')
for s:f in ['/scripts/el7/sanitize.sh', '/tests/test_sanitize.vim', '/scripts/el7/make-bundle.sh']
  call writefile(readfile(g:cv_root . s:f), s:d . '/self/' . fnamemodify(s:f, ':t'))
endfor
call writefile(['none ' . 'of these'], s:d . '/other.txt')
let s:out = system(printf('CV_PRIVATE_WORDS=%s HOME=%s bash %s --check %s 2>&1', shellescape(s:d . '/other.txt'), '/home/' . 'other', shellescape(s:sh), shellescape(s:d . '/self')))
call TEqual(v:shell_error, 0, 'not in the check and its test (' . s:out . ')')

" A directory is replaced by one of the same length only: nothing may move.
for s:pair in ['/home/bldr => /home/users', '/home/bldr/ => /home/user/', 'bldr => user']
  let s:words = s:d . '/pair.txt'
  call writefile([s:pair], s:words)
  let [s:rc, s:out] = s:run(s:b)
  call TEqual(s:rc, 2, s:pair . ': refused')
  call TMatch(s:out, 'two directories of the same length', s:pair . ': says why')
  call TTrue(stridx(s:out, 'bldr') < 0, s:pair . ': is not printed')
endfor

let s:words = s:d . '/none.txt'
let [s:rc, s:out] = s:run('--check ' . s:b)
call TEqual(s:rc, 0, 'no list: general words only')
call TMatch(s:out, 'only the general words', 'no list: said so')
call TEqual(s:run('--check ' . shellescape(s:d . '/missing'))[0], 2, 'no such directory')

" make-bundle.sh runs it on the finished stage, before the tar.
let s:mk = join(readfile(g:cv_root . '/scripts/el7/make-bundle.sh'), "\n")
call TMatch(s:mk, '"\$HERE/sanitize\.sh" "\$B"\n\+echo "== tar"', 'make-bundle.sh: runs it last')
call TMatch(s:mk, '\ntar -C "\$STAGE" --owner=0 --group=0 --numeric-owner --sort=name -czf \("\$OUT_DIR/\$NAME\.tar\.gz"\) "\$NAME"\n"\$HERE/sanitize\.sh" --check \1\n',
      \ 'make-bundle.sh: packs for nobody and checks the tarball')
call TMatch(s:mk, "-name '\\*\\.orig' -o -name '\\*\\.rej'", 'make-bundle.sh: stops on what patch leaves')
call TMatch(join(readfile(g:cv_root . '/scripts/fetch-extras.sh'), "\n"), '\<patch -s -p1 --no-backup-if-mismatch ', 'fetch-extras.sh: patch leaves no copies')

" Every licence text we keep for the bundle is named in its list.
let s:list = join(readfile(g:cv_root . '/scripts/el7/bundle/licenses-README.txt'), "\n")
for s:f in glob(g:cv_root . '/scripts/el7/bundle/licenses/*.txt', 0, 1)
  call TTrue(stridx(s:list, fnamemodify(s:f, ':t')) > 0, 'licenses-README.txt names ' . fnamemodify(s:f, ':t'))
endfor

" What is shipped points at no file that make-bundle.sh leaves out, unless it
" says that the file is in the source repository.
let s:left = '\<\%(README\|BUILD\)\.md\|docs/assets/'
let s:list = g:cv_root . '/scripts/internal.txt'
for s:f in filereadable(s:list) ? filter(readfile(s:list), 'v:val =~# "/\\|\\.md$"') : []
  let s:left .= '\|' . (s:f =~# '^docs/.*\.md$' ? '\<' . escape(fnamemodify(s:f, ':t'), '.') : glob2regpat(s:f)[1 : -2])
endfor
let s:bad = []
for s:f in glob(g:cv_root . '/{plugin,autoload/**}/*.vim', 0, 1)
      \ + map(['QUICKSTART', 'MANUAL', 'KNOWN_ISSUES', 'CHANGELOG', 'EXTRAS', 'PARITY', 'ARCHITECTURE', 'RTL_STYLE'], 'g:cv_root . "/docs/" . v:val . ".md"')
  let s:before = ''
  for s:l in readfile(s:f)
    if s:l =~# s:left && s:before . s:l !~# '源码仓库'
      call add(s:bad, fnamemodify(s:f, ':t') . ': ' . s:l)
    endif
    let s:before = s:l
  endfor
endfor
call TEqual(s:bad, [], 'no pointer to a file that is not shipped')

call TDone('test_sanitize')

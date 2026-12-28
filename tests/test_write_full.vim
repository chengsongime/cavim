" The disk is full in the middle of an edit of three files.  A file size limit makes
" the write of the middle one fail like a full disk or quota does (EFBIG): every
" file on disk is all old or all new, the failed one is named and keeps its
" change in the buffer, and :cvundo takes the others back.
execute 'source' fnameescape(expand('<sfile>:p:h') . '/lib.vim')
if empty($CAVIM_TEST_LIMITED)
  " This test in a Vim with the limit (64 KiB).  The signal that comes with it
  " would end Vim, a full disk sends none: it is blocked before Vim starts.
  if !executable('perl')
    call TNote('SKIPPED: no perl to block the signal of the size limit')
    call TDone('test_write_full')
  endif
  let $CAVIM_TEST_LIMITED = '1'
  call system('bash -c ' . shellescape('ulimit -f 64; exec perl -e ' . shellescape('use POSIX; '
        \ . 'sigprocmask(SIG_BLOCK, POSIX::SigSet->new(SIGXFSZ)) or die; exec @ARGV or die')
        \ . ' ' . join(map([v:progpath, '-Nu', g:cv_root . '/tests/minimal.vim', '-c', 'source ' . fnameescape(expand('<sfile>:p'))],
        \ 'shellescape(v:val)')) . ' </dev/null >/dev/null 2>&1'))
  if v:shell_error || getfsize($CAVIM_TEST_RESULT) <= 0
    cquit 1
  endif
  qall!
endif
set nomore hidden
let s:dir = resolve(TCopyFixture('update_two'))
execute 'edit' fnameescape(s:dir . '/top.sv')
call TTrue(TWaitForServer(), 'server ready')

function! s:run(label, options, link) abort
  %bwipeout!
  execute 'edit' fnameescape(s:dir . '/top.sv')
  call TTrue(TWaitForServer(), 'server ready')
  set writebackup& backupcopy& backupskip=
  execute a:options
  let l:files = map(['a', 'b', 'c'], 's:dir . "/" . v:val . "_" . a:link . ".sv"')
  let l:old = {}
  for l:f in l:files
    let l:lines = ['module ' . fnamemodify(l:f, ':t:r') . ';', 'endmodule']
    if l:f ==# l:files[1]
      " 500 bytes below the limit.
      let l:lines += repeat(['// ' . repeat('x', 96)], 650)
      let l:lines += ['// ' . repeat('y', 65536 - 500 - 4 - strlen(join(l:lines, "\n") . "\n"))]
      if a:link
        call system('ln -s ' . shellescape(l:f . '.real') . ' ' . shellescape(l:f))
      endif
    endif
    call writefile(l:lines, l:f)
    let l:old[l:f] = {'before': l:lines, 'disk': readblob(l:f)}
  endfor
  call TEqual(getfsize(l:files[1]), 65536 - 500, a:label . ': the file is near the limit')
  let l:text = '// ' . repeat('z', 1000)
  let l:edits = map(copy(l:files), {_, f -> {'textDocument': {'uri': cavim#lsp#uri_from_fname(f)}, 'edits': [{'range':
        \ {'start': {'line': 0, 'character': 0}, 'end': {'line': 0, 'character': 0}}, 'newText': l:text . "\n"}]}})
  call cavim#config_set({'test_confirms': []})
  messages clear
  call TEqual(cavim#connect#apply_plan('a -> c', l:old, {'documentChanges': l:edits}), 1, a:label . ': applied')

  call TEqual(g:cavim_last_apply.saved, [l:files[0], l:files[2]], a:label . ': the others are saved')
  for l:f in [l:files[0], l:files[2]]
    call TEqual(readfile(l:f), [l:text] + l:old[l:f].before, a:label . ': all new on disk')
  endfor
  call TEqual(map(copy(g:cavim_last_apply.failed), 'v:val[0]'), [l:files[1]], a:label . ': one failed')
  call TMatch(execute('messages'), 'could not be saved:\_s\+\S*b_\d\.sv: E514', a:label . ': and is named')
  call TTrue(readblob(l:files[1]) ==# l:old[l:files[1]].disk, a:label . ': all old on disk: ' . getfsize(l:files[1]))
  let l:bnr = bufnr(l:files[1])
  call TEqual([getbufline(l:bnr, 1)[0], getbufvar(l:bnr, '&modified')], [l:text, 1], a:label . ': its change is in the buffer')

  call cavim#config_set({'test_confirms': [1]})
  CvUndo
  for l:f in l:files
    call TTrue(readblob(l:f) ==# l:old[l:f].disk, a:label . ': undone on disk: ' . fnamemodify(l:f, ':t'))
    call TEqual(getbufline(bufnr(l:f), 1, '$'), l:old[l:f].before, a:label . ': and in the buffer')
    call TFalse(getbufvar(bufnr(l:f), '&modified'), a:label . ': nothing left to save')
  endfor
  call map(l:files, 'delete(v:val)')
endfunction

call s:run('as shipped', '', 0)
call s:run('no backup', 'set nowritebackup', 0)
call s:run('a link, no backup in this directory', 'set backupskip=*', 1)
call TDone('test_write_full')

" vim-signify starts a version control tool only when there is a reason: the
" tools the file can belong to, and at rest only when the text changed.
execute 'source' fnameescape(expand('<sfile>:p:h') . '/lib.vim')
" signify starts nothing twice while Vim is starting: the test runs after that.
call TInTerminal(expand('<sfile>:p'), 40, 130)
if has('vim_starting')
  execute 'autocmd VimEnter * ++once ++nested source' fnameescape(expand('<sfile>:p'))
  finish
endif
set nomore hidden
let s:dir = tempname()
call mkdir(s:dir . '/bin', 'p')
call mkdir(s:dir . '/work/.git', 'p')
call mkdir(s:dir . '/work/rtl', 'p')
let s:log = s:dir . '/log'
for s:t in ['git', 'svn', 'hg', 'p4']
  call writefile(['#!/bin/sh', 'echo ' . s:t . ' >> ' . shellescape(s:log)], s:dir . '/bin/' . s:t)
  call setfperm(s:dir . '/bin/' . s:t, 'rwxr-xr-x')
endfor
let $PATH = s:dir . '/bin:' . $PATH
for s:v in ['P4PORT', 'P4CLIENT', 'P4CONFIG', 'P4USER', 'P4ENVIRO', 'GIT_DIR']
  execute 'unlet! $' . s:v
endfor
" ~/.p4enviro would name a server too.
let $HOME = s:dir
for s:f in ['a', 'b', 'c']
  call writefile(['module ' . s:f . ';', 'endmodule'], s:dir . '/work/rtl/' . s:f . '.v')
endfor
" The directory of tempname() may itself be below a repository.
let s:out = trim(system('mktemp -d /tmp/cavim-signify.XXXXXX'))
call writefile(['module o;', 'endmodule'], s:out . '/out.v')

function! s:runs() abort
  return filereadable(s:log) ? readfile(s:log) : []
endfunction
" Until n tools ran and signify has taken their results.
function! s:wait(n) abort
  for l:i in range(500)
    if len(s:runs()) >= a:n && g:signify_detecting == 0 && empty(filter(['git', 'svn', 'hg', 'perforce'],
          \ {_, v -> type(getbufvar('%', 'sy_job_id_' . v, 0)) == v:t_job}))
      return 1
    endif
    sleep 10m
  endfor
  return 0
endfunction

call TEqual(cavim#extras#state('vim-signify'), 'loaded', 'vim-signify loaded')
execute 'edit' fnameescape(s:dir . '/work/rtl/a.v')
call TTrue(s:wait(1), 'the tool of the repository ran')
call TEqual(s:runs(), ['git'], 'a file below .git: only git, no svn, hg, p4')
call TEqual(get(b:sy, 'vcs', []), ['git'], 'git found')

" Nothing changed: the cursor may rest as often as it likes.
for s:i in range(5)
  doautocmd <nomodeline> CursorHold
  call TEqual(type(b:sy_job_id_git), v:t_number, 'no job after rest ' . s:i . ' with nothing changed')
endfor
call setline(2, 'endmodule // a')
doautocmd <nomodeline> CursorHold
call TTrue(s:wait(2), 'changed text: a new diff at rest')
call TEqual(s:runs(), ['git', 'git'], 'five rests with nothing changed started nothing')
let s:ticks = [b:sy_tick, b:changedtick, b:sy_job_id_git]
doautocmd <nomodeline> CursorHoldI
let s:ticks += [b:sy_job_id_git]
silent write
call TTrue(s:wait(3), 'a new diff after :w')
call TEqual(len(s:runs()), 3, 'and none at the rest before it; text of the diff, text now, job before and after the rest: ' . string(s:ticks))

" Undone, back to the text of the file: that is a change, too.
let &g:undolevels = &g:undolevels   " what follows is undone alone
call setline(2, 'endmodule // b')
doautocmd <nomodeline> CursorHold
call TTrue(s:wait(4), 'changed again')
silent undo
call TFalse(&modified, 'undone')
doautocmd <nomodeline> CursorHold
call TTrue(s:wait(5), 'a new diff after the undo')

" Perforce has no directory: the environment says whether it is used.
let $P4PORT = 'nowhere:1666'
execute 'edit' fnameescape(s:dir . '/work/rtl/b.v')
call TTrue(s:wait(8), 'git and p4 for the next file')
call TEqual(sort(s:runs()[5:]), ['git', 'p4', 'p4'], 'P4PORT set: p4 info and p4 diff too')
call TEqual([g:signify_detecting, b:sy.detecting], [0, 0], 'both searches are over, also the one that ended last')
unlet $P4PORT

" Outside of a repository: nothing at all.  c.v after it shows that the time was there.
execute 'edit' fnameescape(s:out . '/out.v')
call TEqual(g:signify_detecting, 0, 'nothing to wait for')
execute 'edit' fnameescape(s:dir . '/work/rtl/c.v')
call TTrue(s:wait(9), 'git for c.v')
call TEqual(s:runs()[8:], ['git'], 'a file outside of a repository started nothing')
call delete(s:out, 'rf')
call TDone()

" The hint of a new file from a template goes with the next key, also with <Esc>, which
" leaves the cursor where it is, and the key does what it does.
execute 'source' fnameescape(expand('<sfile>:p:h') . '/lib.vim')
call TTrue(has('terminal'), 'a Vim with terminal windows')
let s:dir = resolve(TCopyFixture('new_file_toml'))
let s:term = term_start([v:progpath, '-Nu', g:cv_root . '/tests/minimal.vim', '-i', 'NONE', '-n', s:dir . '/core.sv'],
      \ {'term_rows': 40, 'term_cols': 140, 'cwd': s:dir})
let s:hint = 'New file from a template: type over the field'

" Whether the screen gets to show pat (a:there) or not to show it.
function! s:screen(pat, there) abort
  let l:start = reltime()
  while reltimefloat(reltime(l:start)) < 10
    if (match(map(range(1, 40), 'term_getline(s:term, v:val)'), a:pat) >= 0) == a:there
      return 1
    endif
    sleep 20m
  endwhile
  return 0
endfunction

call TTrue(s:screen('module core', 1), 'started')
for [s:file, s:key, s:after, s:name] in [['one.sv', "\<Esc>", '', '<Esc>'], ['two.sv', "\<Tab>", '', '<Tab>'],
      \ ['three.sv', 'my_name', 'my_name', 'a name']]
  call term_sendkeys(s:term, ':edit ' . s:file . "\<CR>")
  call TTrue(s:screen(s:hint, 1), s:name . ': the hint')
  call term_sendkeys(s:term, s:key)
  call TTrue(s:screen(s:hint, 0), s:name . ': it goes')
  call TTrue(empty(s:after) || s:screen(s:after, 1), s:name . ': and is typed')
  call term_sendkeys(s:term, "\<Esc>:echo 'mode ' .. mode(1)\<CR>")
  call TTrue(s:screen('^mode n ', 1), s:name . ': and then a command')
  call term_sendkeys(s:term, ":silent write | bwipeout\<CR>")
endfor
call term_sendkeys(s:term, ":qa!\<CR>")
let s:start = reltime()
while term_getstatus(s:term) !~# 'finished' && reltimefloat(reltime(s:start)) < 10
  sleep 20m
endwhile
call TMatch(term_getstatus(s:term), 'finished', 'quits')
call TDone('test_new_file_hint')

" ":g/x/normal A..." leaves Insert mode on every line it changes: what our
" autocommands ask for then is done once, when Vim is idle again.
execute 'source' fnameescape(expand('<sfile>:p:h') . '/lib.vim')
set nomore
let s:dir = TCopyFixture('interface')
execute 'edit' fnameescape(s:dir . '/m_top.sv')
call TTrue(TWaitForServer(), 'server ready')
call append(line('$'), map(range(400), '"// line " . v:val'))
let s:prof = tempname()
execute 'profile start' fnameescape(s:prof)
profile func cavim#inlay#schedule
profile func *_hold
g/^\/\/ line/normal! A changed
call TEqual(len(filter(getline(1, '$'), 'v:val =~# "^// line \\d\\+ changed$"')), 400, 'every line changed')
for s:i in range(200)
  if get(b:, 'cavim_inlay_tick', -1) == b:changedtick | break | endif
  sleep 20m
endfor
call TEqual(get(b:, 'cavim_inlay_tick', -1), b:changedtick, 'hints of the last text are asked for')
profile stop
let s:calls = {}
for s:line in readfile(s:prof)
  if s:line =~# '^FUNCTION' | let s:name = matchstr(s:line, '\w\+\ze()$') | endif
  if s:line =~# '^Called \d' | let s:calls[s:name] = str2nr(matchstr(s:line, '\d\+')) | endif
endfor
call TTrue(has_key(s:calls, 'schedule') && s:calls.schedule < 10, 'the hints: not once per line: ' . string(s:calls))
call TTrue(max(values(filter(copy(s:calls), 'v:key =~# "hold$"'))) < 10, 'the other plugins: neither')
call TDone('test_g_normal')

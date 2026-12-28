" AutoFF with nothing to insert says which register names it looks for and where a
" project with other names (x_next, x_reg) writes them; written there, it finds the pair.
" x_d with x_q is a pair without that.
execute 'source' fnameescape(expand('<sfile>:p:h') . '/lib.vim')
let s:dir = TCopyFixture('autoff_names')
let s:dq = readfile(s:dir . '/m_dq.sv')
call writefile(map(copy(s:dq), 'substitute(substitute(v:val, "_d\\>", "_next", "g"), "_q\\>", "_reg", "g")'), s:dir . '/m_dq.sv')
execute 'edit' s:dir . '/m_dq.sv'
call TTrue(TWaitForServer(), 'server ready')

function! s:run() abort
  return cavim#autoff#run(cavim#lsp#buffer_uri(), search('done_\w\+, done_\w\+', 'n') - 1, 1)
endfunction
function! s:said() abort
  return get(filter(split(execute('messages'), "\n"), 'v:val =~# "AutoFF: nothing"'), -1, '')
endfunction

call TEqual(s:run(), 0, 'nothing to insert')
call TMatch(s:said(), 'for x/nxt_x, cur_st/nxt_st, x_d/x_q, r_x; others: \[autoff\] register_pattern in lazyverilog\.toml', 'the names it knows and the option')
call TTrue(strdisplaywidth(s:said()) <= 130, 'one line: ' . strdisplaywidth(s:said()))

" ---- what the message says to write
execute 'split' fnameescape(s:dir . '/lazyverilog.toml')
call append('$', ['', '[autoff]', 'register_pattern = "_reg$"'])
silent write
close
let g:cavim.test_confirms = [1]
let s:ok = 0
for s:i in range(100)
  let s:ok = s:run()
  if s:ok | break | endif
  sleep 100m
endfor
call TEqual(s:ok, 1, 'the pair is found')
call TEqual(len(filter(getline(1, '$'), 'v:val =~# "^\\s*done_reg <= done_next;"')), 1, 'and assigned')
messages clear
call TEqual(s:run(), 0, 'once')
call TMatch(s:said(), 'cur_st/nxt_st, /_reg\$/; others: \[autoff\] register_pattern', 'now with the pattern of the project')

" ---- x_d, x_q
execute 'edit' s:dir . '/lazyverilog.toml'
silent $delete _
silent write
call writefile(s:dq, s:dir . '/dq.sv')
execute 'edit' s:dir . '/dq.sv'
let g:cavim.test_confirms = [1]
let s:ok = 0
for s:i in range(100)
  let s:ok = s:run()
  if s:ok | break | endif
  sleep 100m
endfor
call TEqual(len(filter(getline(1, '$'), 'v:val =~# "^\\s*done_q <= done_d;"')), 1, 'x_d and x_q are a pair')
call TDone('test_autoff_names')

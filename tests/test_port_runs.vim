" The ports of a long list are read many lines at once: each of them once, in order, and
" with the condition it stands under, with the comma behind it and in front of it.
execute 'source' fnameescape(expand('<sfile>:p:h') . '/lib.vim')
set nomore hidden noswapfile
let s:dir = TCopyFixture('port_runs')
execute 'edit' fnameescape(s:dir . '/top.sv')
call TTrue(TWaitForServer(), 'server ready')
for s:i in range(100)
  if len(cavim#inst#modules()) >= 3 | break | endif
  sleep 100m
endfor

function! s:names(name, n) abort
  return map(range(a:n), 'a:name . v:val')
endfunction

function! s:under(header, place) abort
  return filter(copy(a:header.names), 'a:header.ports[v:val] ==# [a:place]')
endfunction

let [s:a, s:s, s:b] = [s:names('a', 9), s:names('s', 6), s:names('b', 40)]
let s:h = cavim#inst#header('behind', [])
let s:c = s:names('c', 7)
let s:t = s:names('t', 5)
call TEqual(s:h.names, ['clk_i'] + s:a + s:s + s:b + s:t + s:c + ['last_a', 'last_b'], 'comma behind: all, in order')
call TEqual(s:under(s:h, []), ['clk_i'] + s:a + s:b + s:c, 'comma behind: always there')
call TEqual(s:under(s:h, [['DFT', 1]]), s:s + ['last_a'], 'comma behind: under `ifdef')
call TEqual(s:under(s:h, [['DFT', 0]]), ['last_b'], 'comma behind: under `else')
call TEqual(s:under(s:h, [['translate_off', 1]]), s:t, 'comma behind: not for synthesis')
let s:h = cavim#inst#header('front', [])
call TEqual(s:h.names, ['clk_i'] + s:a + s:s + s:b, 'comma in front: all, in order')
call TEqual(s:under(s:h, []), ['clk_i'] + s:a + s:b, 'comma in front: always there')
call TEqual(s:under(s:h, [['DFT', 1]]), s:s, 'comma in front: under `ifdef')

" The message of a new instance.
messages clear
call cavim#config_set({'test_selects': [0], 'test_confirms': []})
call cursor(4, 1)
CvInst front
let s:said = filter(split(execute('messages'), "\n"), 'v:val =~# "Inst"')
call TEqual(len(s:said), 1, 'one message')
call TMatch(get(s:said, 0, ''), 'not written, off now: \.s0, .*`ifdef DFT', 'what is off now')
call TTrue(search('\.b39\>', 'nw') > 0 && !search('\.s0\>', 'nw'), 'written: what is there')
call TDone()

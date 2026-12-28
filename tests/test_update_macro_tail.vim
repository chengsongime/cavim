" CvUpdate: a macro that brings a port or a parameter right behind a default value, and one
" with a text for all and another one under an `ifdef.
execute 'source' fnameescape(expand('<sfile>:p:h') . '/lib.vim')
set nomore hidden noswapfile
let s:dir = TCopyFixture('port_macro_tail')
execute 'edit' fnameescape(s:dir . '/top.sv')
call TTrue(TWaitForServer(), 'server ready')
for s:i in range(100)
  if len(filter(cavim#inst#modules(), 'v:val =~# "^k_"')) >= 18 | break | endif
  sleep 100m
endfor
let s:lines = getline(1, '$')

" Updates the instance of k_{name}: [its lines without blanks, what it says and shows]; the
" buffer is as before then.
function! s:update(name) abort
  messages clear
  let g:cavim_last_confirm_preview = []
  call cavim#config_set({'test_selects': [1, 0], 'test_confirms': [1]})
  execute 'CvUpdate' 'k_' . a:name
  let l:said = join(filter(split(execute('messages'), "\n"), 'v:val =~# "^\\[Cavim\\] CvUpdate"') + g:cavim_last_confirm_preview, "\n")
  let l:from = search('^  k_' . a:name . '\>', 'nw')
  call cursor(l:from, 1)
  let l:text = join(map(getline(l:from, search('^  );', 'nW')), 'substitute(v:val, "\\s", "", "g")'))
  silent %delete _
  call setline(1, s:lines)
  call cavim#lsp#wait_parsed(bufnr('%'), 10000)
  return [l:text, l:said]
endfunction

" ── behind a default value ───────────────────────────────────────────────
for s:name in ['param', 'string', 'group', 'word', 'call', 'branch', 'body']
  let [s:text, s:said] = s:update(s:name)
  call TMatch(s:text, '#( \.P(1), \.D(2), \.E(3) /\*CVstale:\.OLD(4)\*/ )', s:name . ': the values stay')
  call TMatch(s:said, '\.D, \.E stay: the module may have them under `ifdef B, from a macro', s:name . ': and it is said')
endfor
for s:name in ['port', 'fill']
  let [s:text, s:said] = s:update(s:name)
  call TMatch(s:text, '(a), \.t_i(t), \.u_i(s) /\*CVstale:\.old_i(s)\*/ )', s:name . ': the connections stay')
  call TMatch(s:said, '\.t_i, \.u_i stay: the module may have them under `ifdef B, from a macro', s:name . ': and it is said')
endfor
let [s:text, s:said] = s:update('value')
call TMatch(s:text, '#( \.P(1), \.D(2) /\*CVstale:\.E(3)\*/ /\*CVstale:\.OLD(4)\*/', 'value: a macro in the value brings nothing')
call TFalse(s:said =~# 'stays\=:', 'value: and nothing is said of it')

" ── a text for all and another one under an `ifdef ───────────────────────
for s:name in ['first', 'undef', 'later', 'shared']
  let [s:text, s:said] = s:update(s:name)
  call TMatch(s:text, '( \.a(a), \.s(s), \.t(t), \.b(b) )', s:name . ': the connections stay, and .z is not written')
  call TMatch(s:said, '\.s, \.t stay: the module may have them under `ifdef DFT, from a macro', s:name . ': and it is said')
  call TMatch(s:said, '\.z [^,]*`ifndef DFT', s:name . ': the condition of .z is said')
endfor
let [s:text, s:said] = s:update('away')
call TMatch(s:text, '( \.a(a), /\*CVstale:\.s(s)\*/ /\*CVstale:\.t(t)\*/ \.b(b) )', 'away: .z is not written')
call TMatch(s:said, '\.z [^,]*`ifndef DFT', 'away: its condition is said')
let [s:text, s:said] = s:update('last')
call TMatch(s:text, '( \.a(a), /\*CVstale:\.s(s)\*/ /\*CVstale:\.t(t)\*/ \.b(b), \.z() )', 'last: only the last text counts')
let [s:text, s:said] = s:update('three')
call TMatch(s:text, '( \.a(a), \.s(s), \.t(t), \.b(b) )', 'three: the connections stay, and .z is not written')
call TMatch(s:said, '\.s stays: the module may have it under `ifdef DFT `ifndef BIST, from a macro', 'three: the condition of .s')
call TMatch(s:said, '\.t stays: the module may have it under `ifdef BIST, from a macro', 'three: the condition of .t')
call TMatch(s:said, '\.z [^,]*`ifndef BIST', 'three: the condition of .z')
let [s:text, s:said] = s:update('again')
call TMatch(s:text, '( \.a(a), \.s(s), \.t(t), \.b(b) )', 'again: the connections stay')
call TMatch(s:said, '\.t stays: the module may have it under `ifdef DFT, from a macro', 'again: the condition of .t')
call TDone('test_update_macro_tail')

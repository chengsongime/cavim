" CvUpdate: what a macro brings that calls another one, that stands in the body of the module,
" whose texts stand in different `include files, or that has very many of them.
execute 'source' fnameescape(expand('<sfile>:p:h') . '/lib.vim')
set nomore hidden noswapfile
let s:dir = TCopyFixture('port_macro_order')
execute 'edit' fnameescape(s:dir . '/top.sv')
call TTrue(TWaitForServer(), 'server ready')
for s:i in range(100)
  if len(filter(cavim#inst#modules(), 'v:val =~# "^k_"')) >= 27 | break | endif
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

" ── the macro calls another one, or stands in the body ───────────────────
for s:name in ['call', 'based', 'inside', 'both', 'semi', 'decls', 'param', 'if_b', 'wrap', 'global', 'use']
  let [s:text, s:said] = s:update(s:name)
  call TMatch(s:text, '#( \.P(1), \.D(2), \.E(3) /\*CVstale:\.OLD(4)\*/ )', s:name . ': the values stay')
  call TMatch(s:said, '\.D, \.E stay: the module may have them under `ifdef B, from a macro', s:name . ': and it is said')
endfor
let [s:text, s:said] = s:update('file')
call TMatch(s:text, '#( \.P(1), \.D(2), \.E(3) /\*CVstale:\.OLD(4)\*/ )', 'file: the values stay')
call TMatch(s:said, '\.D, \.E stay: the module may have them under a condition in `include "decls\.svh"', 'file: and it is said')
let [s:text, s:said] = s:update('deep')
call TMatch(s:text, '#( \.P(1), \.D(2), \.E(3) /\*CVstale:\.OLD(4)\*/ )', 'deep: what the file includes counts, too')
call TMatch(s:said, '\.D stays: the module may have it under a condition in `include "decls_in\.svh"', 'deep: and it is said')
call TMatch(s:said, '\.E stays: the module may have it under a condition in `include "decls\.svh"', 'deep: and it is said of its macro')
let [s:text, s:said] = s:update('port')
call TMatch(s:text, '(a), \.t_i(t), \.u_i(s) /\*CVstale:\.old_i(s)\*/ )', 'port: the connections stay')
call TMatch(s:said, '\.t_i, \.u_i stay: the module may have them under `ifdef B, from a macro', 'port: and it is said')
let [s:text, s:said] = s:update('unknown')
call TMatch(s:text, '#( \.P(1), \.D(2), \.E(3), \.OLD(4) )', 'unknown: all the values stay')
call TMatch(s:said, '\.D, \.E, \.OLD stay: the module may have them under a condition in `NOWHERE, look there', 'unknown: and it is said')
for s:name in ['value', 'plain']
  let [s:text, s:said] = s:update(s:name)
  call TMatch(s:text, '#( \.P(1) /\*CVstale:\.D(2)\*/ /\*CVstale:\.E(3)\*/ /\*CVstale:\.OLD(4)\*/', s:name . ': its macros bring nothing')
  call TFalse(s:said =~# 'stays\=:', s:name . ': and nothing is said of them')
endfor

" ── texts in different files ─────────────────────────────────────────────
for s:name in ['below', 'guarded', 'there', 'two', 'nested', 'branch']
  let [s:text, s:said] = s:update(s:name)
  call TMatch(s:text, '( \.a(a), \.s(s), \.t(t), \.b(b) )', s:name . ': the connections stay, and .z is not written')
  call TMatch(s:said, '\.s, \.t stay: the module may have them under `ifdef DFT, from a macro', s:name . ': and it is said')
  call TMatch(s:said, '\.z [^,]*`ifndef DFT', s:name . ': the condition of .z is said')
endfor
let [s:text, s:said] = s:update('taken')
call TMatch(s:text, '( \.a(a), \.b(b) )', 'taken: .z is not written')
call TMatch(s:said, '\.z [^,]*`ifndef DFT', 'taken: its condition is said')
let [s:text, s:said] = s:update('last')
call TMatch(s:text, '( \.a(a), /\*CVstale:\.s(s)\*/ /\*CVstale:\.t(t)\*/ \.b(b), \.z() )', 'last: only the last text counts')

" ── very many conditions ─────────────────────────────────────────────────
let [s:text, s:said] = s:update('many')
call TMatch(s:text, '( \.a(a), ' . join(map(range(10), '"\\.t" . v:val . "(t),"')) . ' \.b(b) )', 'many: the connections stay, and .z is not written')
call TMatch(s:said, '\.z may be under a condition in `PM', 'many: .z has a condition')
call TMatch(s:said, '\.t9 stays: the module may have it under `ifdef B9 `ifdef C9,', 'many: a short one is said in full')
call TTrue(max(map(split(s:said, "\n"), 'strlen(v:val)')) < 1000, 'many: the messages stay short: ' . s:said)
let [s:text, s:said] = s:update('real')
call TMatch(s:text, '( \.a(a), \.r0(t), \.r1(t), \.r2(t), \.r3(t), \.b(b) )', 'real: the connections stay, and .z is not written')
call TTrue(max(map(split(s:said, "\n"), 'strlen(v:val)')) < 700, 'real: the messages stay short: ' . s:said)
call TDone('test_update_macro_order')

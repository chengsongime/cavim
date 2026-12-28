" AutoFF in a module with plain `always @(posedge clk)`: the menu says what is
" missing, and AutoFF All does not end with "already up to date?".
execute 'source' fnameescape(expand('<sfile>:p:h') . '/lib.vim')

let s:dir = TCopyFixture('autoff_verilog')
execute 'edit' fnameescape(s:dir . '/m_cnt.v')
call TTrue(TWaitForServer(), 'server ready')
call TTrue(cavim#lsp#wait_parsed(bufnr('%'), 30000), 'file parsed')
let s:l = search('reg \[3:0\] cnt;', 'n')
call cursor(s:l, 1)
let s:before = getline(1, '$')

let g:cavim.test_selects = [-1]
call cavim#codeaction#open(s:l, s:l)
let s:items = get(g:, 'cavim_last_select', [])
call TEqual(filter(copy(s:items), 'v:val =~# "^AutoFF: insert"'),
      \ ['AutoFF: insert FF assignments  (unavailable: needs an always_ff block, this module has only always @(...))'],
      \ 'AutoFF is listed with the reason')

let s:all = match(s:items, '^AutoFF All')
call TTrue(s:all >= 0, 'AutoFF All is offered')
let g:cavim.test_selects = [s:all]
call execute('messages clear')
call cavim#codeaction#open(s:l, s:l)
let s:said = execute('messages')
call TMatch(s:said, 'AutoFF All.*needs an always_ff block, this module has only always', 'AutoFF All names the block it needs')
call TFalse(s:said =~# 'already up to date', 'and does not guess another reason')
call TEqual(getline(1, '$'), s:before, 'buffer unchanged')

call TDone('test_autoff_verilog')

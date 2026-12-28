" A code action the server marks `disabled` (AutoFF on a register whose
" always_ff has no begin) is listed with its reason; picking it runs nothing.
execute 'source' fnameescape(expand('<sfile>:p:h') . '/lib.vim')

let s:dir = TCopyFixture('autoff_nobegin')
execute 'edit' s:dir . '/m_nobegin.sv'
call TTrue(TWaitForServer(), 'server ready')
sleep 400m
let s:l = search('w_d, r_d', 'n')
call cursor(s:l, 1)

let s:before = getline(1, '$')
let g:cavim.test_selects = [-1]
call cavim#codeaction#open(s:l, s:l)
let s:items = get(g:, 'cavim_last_select', [])
call TNote('menu: ' . string(s:items))
let s:autoff = filter(copy(s:items), 'v:val =~# "^AutoFF: insert"')
call TEqual(len(s:autoff), 1, 'AutoFF listed once')
call TEqual(get(s:autoff, 0, ''),
      \ "AutoFF: insert FF assignments  (unavailable: always_ff block missing 'begin')",
      \ 'AutoFF shows why it is unavailable')

" Picking it: a message, no change.
let g:cavim.test_selects = [index(s:items, s:autoff[0])]
call execute('messages clear')
call cavim#codeaction#open(s:l, s:l)
call TEqual(getline(1, '$'), s:before, 'buffer unchanged')
call TTrue(execute('messages') =~# "unavailable: always_ff block missing 'begin'",
      \ 'reason echoed')

" A plain line offers no disabled AutoFF.
let s:l2 = search('^assign w_d', 'n')
let g:cavim.test_selects = [-1]
call cavim#codeaction#open(s:l2, s:l2)
call TEqual(filter(copy(get(g:, 'cavim_last_select', [])), 'v:val =~# "unavailable"'),
      \ ['AutoFF All: insert all FF assignments  (unavailable: no always_ff block of this module has a reset and an else branch'
      \   . ' with each `end` first on its line; insert one first with "Insert always_ff block")'],
      \ 'on a non-declaration line only the one for the module, with its reason')

call TDone('test_codeaction_disabled')

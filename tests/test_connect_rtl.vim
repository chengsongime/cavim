" What :Connect and the interface table write is RTL that compiles and says
" what the preview said, on connect_rtl.  Each case
" applies one connection, compiles without DBG (the editor has it defined) and
" puts everything back with :ConnectUndo or from a copy.
execute 'source' fnameescape(expand('<sfile>:p:h') . '/lib.vim')
set nomore noswapfile

let s:dir = TCopyFixture('connect_rtl')
let s:files = filter(readfile(s:dir . '/design.f'), 'v:val =~# "v$"')
let s:orig = {}
for s:f in s:files
  let s:orig[s:f] = readfile(s:dir . '/' . s:f)
endfor

function! s:text(f) abort
  let l:bnr = bufnr(s:dir . '/' . a:f)
  return join(l:bnr > 0 && bufloaded(l:bnr) ? getbufline(l:bnr, 1, '$') : readfile(s:dir . '/' . a:f), "\n")
endfunction

function! s:unchanged(tag) abort
  call TEqual(filter(copy(s:files), {_, f -> s:text(f) !=# join(s:orig[f], "\n")}), [], a:tag . ': nothing changed')
endfunction

" Errors, implicit nets and port width warnings of the files on disk; an open
" input is none of them.
function! s:compile(tag, ...) abort
  silent! wall
  if !executable('iverilog')
    return
  endif
  let l:out = systemlist('cd ' . shellescape(s:dir) . ' && ' . (a:0 ? a:1 : 'iverilog -g2012 -Wall -s top -o /dev/null '
        \ . join(s:files)))
  let l:bad = map(filter(copy(l:out), 'v:val =~# "error\\|implicit\\|expects"'), 'substitute(v:val, "^\\S*", "", "")')
  call TEqual(l:bad, a:0 > 1 ? a:2 : s:clean, a:tag . ': compiles')
endfunction

function! s:connect(route, confirms, inputs, ...) abort
  call win_gotoid(s:win)
  call cavim#config_set({'test_selects': a:0 ? copy(a:1) : [], 'test_confirms': copy(a:confirms), 'test_inputs': copy(a:inputs)})
  let g:cavim_last_confirm = ''
  let g:cavim_last_confirm_preview = []
  messages clear
  let v:errmsg = ''
  execute 'Connect' a:route
  return execute('messages')
endfunction

function! s:undo(tag) abort
  call cavim#config_set({'test_confirms': [1]})
  ConnectUndo
  silent! wall
  call s:unchanged(a:tag . ', undone')
endfunction

function! s:applied(tag, route, confirms, inputs, ...) abort
  let l:m = call('s:connect', [a:route, a:confirms, a:inputs] + a:000)
  call TMatch(l:m, 'Connect: applied', a:tag . ': applied')
  call TEqual(g:cavim.test_confirms, [], a:tag . ': every question asked')
endfunction

if !executable('iverilog')
  call TNote('compile checks SKIPPED (no iverilog)')
endif
execute 'edit' s:dir . '/top.sv'
let s:win = win_getid()
call TTrue(TWaitForServer(), 'server ready')
for s:i in range(200)
  call cavim#index#invalidate()
  let s:idx = cavim#index#get(cavim#lsp#buffer_uri(), [])
  if !empty(filter(copy(get(s:idx, 'instances', [])), 'v:val.hierarchical_path ==# "top.u_old.u_b.u_d"')) && !get(s:idx, 'parsing', 0)
    break
  endif
  sleep 100m
endfor
" The fixture itself has one narrow net on purpose.
let s:clean = []
if executable('iverilog')
  let s:clean = filter(systemlist('cd ' . shellescape(s:dir) . ' && iverilog -g2012 -Wall -s top -o /dev/null '
        \ . join(s:files)), 'v:val =~# "error\\|implicit\\|expects"')
  call TTrue(len(s:clean) == 1 && s:clean[0] =~# 'dat) of prod expects 8 bits, got 4', 'fixture: ' . string(s:clean))
  let s:clean = map(s:clean, 'substitute(v:val, "^\\S*", "", "")')
endif

" ---- 01, 02, 03: a one-line instance; the wire in front of its first use, outside `ifdef ----
call s:applied('one line', 'top.u_prod.dat top.u_one.dat', [1], [])
let s:t = s:text('top.sv')
call TMatch(s:t, "cons u_one (.clk (clk), .q (q\\[0\\]),\n *\\.dat *(\\k\\+));", '01: the item is added to the list')
call TMatch(s:t, "logic \\[7:0\\] own;\n  logic \\[7:0\\] prod_dat;\n`ifdef DBG", '02, 03: declared before the `ifdef and before its uses')
call s:compile('01, 02, 03')
call s:undo('01, 02, 03')

" ---- 05: the plain instance, not the one of that name in a generate block -----------
call s:applied('generate', 'top.u_prod.dat top.u_dup.dat', [1], [])
call TMatch(s:text('top.sv'), "  cons u_dup (.clk (clk), .q (q\\[2\\]),\n *\\.dat *(prod_dat)); // see (a);", '05, 07: the plain u_dup')
call TMatch(s:text('top.sv'), "    cons u_dup (.clk (clk), .q (q\\[1\\]));", '05: the generated one is as it was')
call s:undo('05')

" ---- 09: positional connections are refused -----------------------------------------
call TMatch(s:connect('top.u_prod.dat top.u_pos.dat', [1, 1, 1], []), 'u_pos: it has positional connections', '09: told why')
call s:unchanged('09')

" ---- 10, 13: parameters, packages and arrays of the leaf ----------------------------
for [s:port, s:decl] in [['vec', 'logic \[11:0\] par_vec;'], ['two', 'logic \[2:0\]\[11:0\] par_two;'],
      \ ['item', 'pk::item_t par_item;'], ['arr', 'logic \[7:0\] par_arr \[3\];']]
  call s:applied('type ' . s:port, 'top.u_par.' . s:port . ' top.u_pac.' . s:port, [1], [])
  call TMatch(s:text('top.sv'), '  ' . s:decl . "\n", '10, 13: ' . s:port)
  call s:compile('10, 13 ' . s:port)
  call s:undo('10, 13 ' . s:port)
endfor

" ---- 04: lane 0 to lane 1, one module text -------------------------------------------
call s:applied('lanes', 'top.u_lane0.u_prod.dat top.u_lane1.u_cons.dat', [1], [])
call TMatch(s:text('lane.sv'), 'output logic \[7:0\] prod_dat,', '04: an output')
call TMatch(s:text('lane.sv'), 'input  logic \[7:0\] prod_dat_in', '04: and an input of another name')
call TMatch(s:text('lane.sv'), 'u_cons (.clk (clk), .q (q),\n *\.dat *(prod_dat_in))', '04: the input feeds u_cons')
call s:compile('04')
call s:undo('04')

" ---- 18: every prompt checks the name and asks again --------------------------------
call s:applied('names', 'top.u_prod.dat top.u_one.dat', [2, 1], ['9x', 'my net', 'always', 'u_mid', 'w_ok'])
call TEqual(g:cavim.test_inputs, [], '18: asked five times')
call TMatch(execute('messages'), "'u_mid' is already used in top (instance)", '18: told why')
call TMatch(s:text('top.sv'), "  logic \\[7:0\\] w_ok;\n", '18: the good name is used')
call s:undo('18 wire')
let s:m = s:connect('mid prod', [], ['busy', 'o_flag'], ['+ New port', '+ New port'])
call TMatch(s:m, "'busy' is already used in mid (signal)", '18: + New port: a signal of the module')
call TMatch(s:m, "mid already has a port 'o_flag'", '18: + New port: a port of the module')
call s:unchanged('18 new port')
" A pass-through port has to have the direction of the route.
let s:m = s:connect('top.u_prod.vec top.u_mid.u_x.vec', [2], ['w_v', 'o_flag', 'clk ', ''])
call TMatch(s:m, "'o_flag' is an existing output of mid", '18: an output is no way in')
call s:unchanged('18 direction')

" ---- 19: a .v file gets Verilog-2001 --------------------------------------------------
execute 'edit' s:dir . '/old.v'
call cavim#lsp#wait_parsed(bufnr('%'))
let s:win = win_getid()
call s:applied('old', 'top.u_old.u_a.u_s.o_r top.u_old.u_b.u_d.i_d', [2, 1], ['w_r', 'o_x', 'i_x'])
call TTrue(s:text('old.v') !~# '\<logic\>' && s:text('old.v') !~# 'input reg', '19: no logic, no input reg')
call TMatch(s:text('old.v'), '  wire \[7:0\] w_r;', '19: a wire')
call s:compile('19', 'iverilog -g2001 -Wall -s old_top -o /dev/null old.v', [])
call s:undo('19')
execute 'edit' s:dir . '/top.sv'

" ---- 23: both ends on one instance; a parent and its child ----------------------------
call s:applied('loop', 'top.u_prod.dat top.u_prod.fb', [1], [])
call TMatch(s:text('top.sv'), 'prod u_prod (.clk (clk),\n *\.dat *(prod_dat),\n *\.fb *(prod_dat));', '23: the loop')
call s:compile('23')
call s:undo('23')
call s:applied('child', 'top.u_mid.o_out top.u_mid.u_p.fb', [1], ['w_mid', 'i_fb'])
call s:compile('23 parent to child')
call s:undo('23 parent to child')

" ---- 24: what an existing port also feeds is named before it is rewired ---------------
call s:connect('top.u_prod.dat top.u_mid.u_x.dat', [0], [])
call TMatch(g:cavim_last_confirm, 'top\.u_mid\.i_bus: cur -> prod_dat', '24: the replacement')
call TMatch(g:cavim_last_confirm, 'also changes mid\.i_bus, line 9: cons u_y', '24: u_y is on it')
call TMatch(g:cavim_last_confirm, 'also changes mid\.i_bus, line 11: assign busy', '24: and an assign')
call s:unchanged('24 declined')

" ---- 25: the net that is there is narrower --------------------------------------------
let s:m = s:connect('top.u_nar.dat top.u_free.dat', [0], [])
call TMatch(g:cavim_last_confirm, 'WIDTH MISMATCH: slim in top is 4 bits', '25: asked')
call TMatch(join(g:cavim_last_confirm_preview, "\n"), 'wire logic \[3:0\] slim at top', '25: shown with its own type')
call s:unchanged('25 declined')

" ---- 28: two files of one name; 26: one of them read-only -----------------------------
call s:connect('top.u_a.u_prod.dat top.u_b.u_cons.dat', [0], [])
let s:pv = g:cavim_last_confirm_preview
let s:part = {}
for s:l in s:pv
  if s:l =~# '^== '
    let s:at = matchstr(s:l, '^== \zs\S*')
    let s:part[s:at] = []
  elseif exists('s:at') && s:l =~# '^   L'
    call add(s:part[s:at], substitute(s:l, '^   L\d*\s*', '', ''))
  endif
endfor
let s:key = filter(keys(s:part), 'v:val =~# "a/blk.sv$"')[0]
call TEqual(sort(s:part[s:key]), ['add output logic [7:0] prod_dat to blk_a', 'connect top.u_a.u_prod.dat(prod_dat)'],
      \ '28: a/blk.sv lists its own changes only')
if $USER !=# 'root'
  call setfperm(s:dir . '/b/blk.sv', 'r--r--r--')
  let s:m = s:connect('top.u_a.u_prod.dat top.u_b.u_cons.dat', [1], [])
  call TMatch(s:m, 'no file was changed:.*blk\.sv: read-only', '26: refused as a whole')
  call s:unchanged('26')
  call setfperm(s:dir . '/b/blk.sv', 'rw-r--r--')
endif

" ---- the interface table ---------------------------------------------------------------
function! s:meta() abort
  return getbufvar(cavim#ui#find_buffer('CavimInterface'), 'cavim_interface', {})
endfunction
function! s:row(side, port) abort
  return index(map(copy(s:meta().row_data), 'v:val[a:side . "_port"]'), a:port) + 1
endfunction
function! s:table(line, a, b) abort
  call win_gotoid(s:win)
  call cursor(a:line, 1)
  execute 'Interface' a:a a:b
  return cavim#ui#find_buffer('CavimInterface')
endfunction
function! s:restore(tag) abort
  call win_gotoid(s:win)
  silent %delete _
  call setline(1, s:orig['top.sv'])
  silent! wall
  call cavim#lsp#wait_parsed(bufnr('%'))
  call s:unchanged(a:tag . ', restored')
endfunction
" 14: u_p and u_c are in two modules; the cursor is in top.
let s:bnr = s:table(search('module top', 'nw') + 5, 'u_p', 'u_c')
call TMatch(getbufline(s:bnr, 1)[0], 'u_p .* in top .* u_c', '14: the table names the module')
call TEqual(s:meta().row_data[s:row('inst1', 'dat') - 1].signal, 'own', "14: top's pair")
" 21: one net, two ports of the second instance; an output nobody uses.
call TEqual(map(filter(copy(s:meta().row_data), 'v:val.signal ==# "own"'), 'v:val.inst2_port'), ['dat', 'alt'], '21: both inputs on own')
call TTrue(s:row('inst1', 'vec') > 0, '21: an output without a connection has a row')
" 15: .alt goes, .dat stays on own on the same line.
call cavim#config_set({'test_confirms': [1]})
messages clear
call cavim#interface#disconnect_row(s:bnr, s:row('inst2', 'alt'))
call TMatch(g:cavim_last_confirm, 'own is still used after this disconnect:', '15: asked')
call TMatch(s:text('top.sv'), '  logic \[7:0\] own;', '15: the declaration stays')
call TMatch(s:text('top.sv'), '\.dat (own), \.alt ()', '15: only .alt is open')
call TMatch(s:text('top.sv'), 'cons u_c (.clk (clk), .dat (link)', "14: the other module's u_c is as it was")
call s:restore('15')

" 12: the wire of C has the elaborated type; 8 bits onto 4 are asked about.
let s:bnr = s:table(search('module top', 'nw') + 5, 'u_par', 'u_pac')
for [s:port, s:decl] in [['vec', 'logic \[11:0\] w_i;'], ['two', 'logic \[2:0\]\[11:0\] w_i;'],
      \ ['item', 'pk::item_t w_i;'], ['arr', 'logic \[7:0\] w_i \[3\];']]
  call cavim#config_set({'test_confirms': []})
  call TEqual(cavim#interface#connect_row(s:bnr, s:row('inst1', s:port), s:row('inst2', s:port), 'w_i'), 1, '12: C ' . s:port)
  call TMatch(s:text('top.sv'), '  ' . s:decl . "\n", '12: ' . s:port)
  call s:compile('12 ' . s:port)
  call s:restore('12 ' . s:port)
  let s:bnr = s:table(search('module top', 'nw') + 5, 'u_par', 'u_pac')
endfor
call cavim#config_set({'test_confirms': [0]})
call TEqual(cavim#interface#connect_row(s:bnr, s:row('inst1', 'dat'), s:row('inst2', 'slim'), 'w_i'), 0, '12: width declined')
call TMatch(g:cavim_last_confirm, 'WIDTH MISMATCH: u_par\.dat is 8 bits, u_pac\.slim 4 bits', '12: width asked')
call s:unchanged('12 width')
" 18: the wire prompt of the table.
call win_gotoid(win_findbuf(s:bnr)[0])
call cavim#config_set({'test_inputs': [string(s:row('inst1', 'dat')), string(s:row('inst2', 'dat')), 'u_mid', 'logic', ''], 'test_confirms': []})
messages clear
call cursor(1, 1)
call cavim#interface#connect_from_view()
call TMatch(execute('messages'), "'u_mid' is already used in top (instance).*'logic' is a SystemVerilog keyword", '18: the table asks again')
call s:unchanged('18 table')

call TDone('test_connect_rtl')

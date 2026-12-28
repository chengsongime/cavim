" Escaped names (`\scan[0] `) of modules, ports and parameters: what is written
" has the backslash and the blank behind the name, or the command says why not.
execute 'source' fnameescape(expand('<sfile>:p:h') . '/lib.vim')
set nomore hidden noswapfile

" ---- the helper ----
call TEqual(map(['clk', 'a$1', 'scan[0]', 'reg', '1st', ''], 'cavim#names#text(v:val)'),
      \ ['clk', 'a$1', '\scan[0] ', '\reg ', '\1st ', ''], 'as RTL has them')
call TEqual(map(['clk', 'scan[0]', 'u-a.b', 'reg', '1st', '[]'], 'cavim#names#plain(v:val)'),
      \ ['clk', 'scan_0', 'u_a_b', 'n_reg', 'n_1st', '_'], 'plain ones made of them')

let s:dir = TCopyFixture('escaped_names')
let s:top = s:dir . '/top.sv'
execute 'edit' fnameescape(s:top)
call TTrue(TWaitForServer(), 'server ready')
for s:i in range(100)
  if len(cavim#inst#modules()) >= 4 | break | endif
  sleep 100m
endfor
function! s:errors() abort
  call cavim#lsp#wait_parsed(bufnr('%'), 10000)
  return map(filter(copy(lsp#diag#GetDiagsForBuf(bufnr('%'))), 'get(v:val, "severity", 1) == 1'),
        \ 'v:val.range.start.line + 1 . ": " . v:val.message')
endfunction
" The lines from the first one with a:from to the one that closes the instance.
function! s:instance(from) abort
  let l:lines = getline(1, '$')
  let l:at = match(l:lines, a:from)
  return l:at < 0 ? [] : map(l:lines[l:at : match(l:lines, ';\s*$', l:at)], 'substitute(v:val, "^\\s*", "", "")')
endfunction
function! s:open(file) abort
  silent! wall
  execute 'edit!' fnameescape(s:dir . '/' . a:file)
  call cavim#lsp#wait_parsed(bufnr('%'), 10000)
endfunction
function! s:said(command, config) abort
  call cavim#config_set(extend({'test_selects': [], 'test_confirms': [], 'test_inputs': []}, a:config))
  messages clear
  execute a:command
  return execute('messages')
endfunction
call TEqual(s:errors(), [], 'the fixture parses')
let s:written = getline(1, "$")

" ---- :cvinst (croc-T28) ----
call cursor(search('^module fresh') + 3, 1)
CvInst scan_cell u_new
call TEqual(expand('<cword>'), 'u_new', ':cvinst: the cursor on the name')
call TEqual(s:instance('scan_cell u_new'), ['scan_cell u_new(', '.clk_i(clk_i),', '.\scan[0] (\scan[0] ),', '.\d.in (\d.in ),',
      \ '.\q[0] (\q[0] ),', '.\reg (\reg )', ');'], ':cvinst: ports')
normal! G
CvInst cell-a
call TEqual(s:instance('cell-a'), ['\cell-a U_CELL_A(', '.\clk[0] (\clk[0] ),', '.\rst_n[0] (\rst_n[0] ),', '.\clk[1] (\clk[1] ),',
      \ '.\a[0] (\a[0] ),', '.\y[0] (\y[0] )', ');'], ':cvinst: a module with such a name')
call TEqual(expand('<cword>'), 'U_CELL_A', ':cvinst: the cursor on its name')
call TTrue(cavim#inst#jumpable(1), '<Tab> has a next field')
call TEqual(s:errors(), [], ':cvinst: it parses')

" ---- AutoWire: the nets of these instances ----
CvAutoWire
let s:text = join(getline(1, '$'), "\n")
call TMatch(s:text, '\n\s*logic\s\+\[3:0\]\s\+\\y\[0\] ;', 'AutoWire: a vector')
call TMatch(s:text, '\n\s*logic\s\+\\reg ;', 'AutoWire: a bit')
call TEqual(s:errors(), [], 'AutoWire: it parses')
edit!

" ---- :cvupdate ----
call s:open('top.sv')
call TEqual(getline(1, '$'), s:written, 'as at the start')
call TMatch(s:said('CvUpdate scan_cell', {'test_selects': [1, 0], 'test_confirms': [3, 1, 1]}), '3 instance(s) updated', ':cvupdate')
call TEqual(s:instance('scan_cell u_old'), ['scan_cell u_old (', '.clk_i    (clk_i),', ".\\scan[0] (1'b0),", '.\d.in    (),',
      \ '.\q[0]    (u_old_q_0),', '.\reg     (u_old_n_reg)', ');'], ':cvupdate: a list with columns')
call TEqual(s:instance('scan_cell \\u_e'), ['scan_cell \u_e[0] (.clk_i(clk_i), .\scan[0] (), .\d.in (), .\q[0] (u_e_0_q_0), .\reg (u_e_0_n_reg));'],
      \ ':cvupdate: a list on one line')
call TTrue(match(getline(1, '$'), 'gone') < 0, ':cvupdate: the port that is gone')
call TEqual(s:errors(), [], ':cvupdate: it parses')

" ---- :cvconnectgroup, :cvconnectexport: refused with the reason ----
call s:open('top.sv')
let s:before = getline(1, '$')
call search('u_src')
for s:command in ['ConnectGroup u_src.bus u_snk.bus link', 'CvConnectExport u_src.bus link']
  call TMatch(s:said(s:command, {}), 'port \\bus_d\[0\] of chip\.u_src has an escaped name, which is not written here: connect this group by hand', s:command)
endfor
call TEqual(getline(1, '$'), s:before, 'nothing written')

" ---- :cvconnect ----
call TMatch(s:said('CvConnect source sink', {'test_selects': ['bus_d[0]', 'bus_d[0]'], 'test_confirms': [1, 1]}), 'Connect: applied', ':cvconnect')
call TEqual(s:instance('source u_src'), ['source u_src (', '.clk_i (clk_i),', '.\bus_d[0] (u_src_bus_d_0)', ');'], ':cvconnect: the source')
call TEqual(s:instance('sink u_snk'), ['sink u_snk (', '.clk_i (clk_i),', '.\bus_d[0] (u_src_bus_d_0)', ');'], ':cvconnect: the sink')
call TMatch(join(getline(1, '$'), "\n"), '\n\s*logic \[3:0\] u_src_bus_d_0;', ':cvconnect: a plain wire')
call TEqual(s:errors(), [], ':cvconnect: it parses')

" ---- :cvnew tb ----
function! s:testbench(module) abort
  call s:open('leaf.sv')
  call search(a:module)
  call cavim#extras#new_command('tb')
  call feedkeys("\<Esc>", 'xt')
  call vsnip#deactivate()
  return expand('%:t')
endfunction
call TEqual(s:testbench('cell-a'), 'tb_cell_a.sv', ':cvnew tb: the file')
call TEqual(s:instance('^\\cell-a'), ['\cell-a  U_DUT (', '.\clk[0]    (clk_0  ),', '.\rst_n[0]  (rst_n_0),', '.\clk[1]    (clk_1  ),',
      \ '.\a[0]      (a_0    ),', '.\y[0]      (y_0    )', ');'], ':cvnew tb: the instance, its clocks and reset')
call TEqual(s:errors(), [], ':cvnew tb: it parses')
call s:testbench('scan_cell')
call TEqual(s:instance('^scan_cell'), ['scan_cell #(', '.\W-1  (W_1)', ') U_DUT (', '.clk_i     (clk_i ),', '.\scan[0]  (scan_0),',
      \ '.\d.in     (d_in  ),', '.\q[0]     (q_0   ),', '.\reg      (n_reg )', ');'], ':cvnew tb: a parameter')
let s:text = join(getline(1, '$'), "\n")
for s:line in ['parameter W_1 = 3;', 'logic \[3:0\] d_in   ;', "    scan_0 = '0;"]
  call TMatch(s:text, '\n' . s:line, ':cvnew tb: ' . s:line)
endfor
call TEqual(s:errors(), [], ':cvnew tb: it parses, too')
call TDone('test_escaped_names')

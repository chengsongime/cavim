" CvUpdate and AutoInst: a port or a parameter whose `ifdef is in an `include file, around
" the `define of a macro or in the body of the module is not stale, and one that is
" really gone is.
execute 'source' fnameescape(expand('<sfile>:p:h') . '/lib.vim')
set nomore hidden noswapfile

function! s:open(define) abort
  silent %bwipeout!
  let l:dir = TCopyFixture('port_brought')
  let l:toml = map(readfile(l:dir . '/lazyverilog.toml'), 'v:val =~# "^define" ? "define = " . a:define : v:val')
  call writefile(l:toml, l:dir . '/lazyverilog.toml')
  execute 'edit' fnameescape(l:dir . '/top.sv')
  call TTrue(TWaitForServer(), 'server ready')
  for l:i in range(100)
    if len(cavim#inst#modules()) >= 20
      break
    endif
    sleep 100m
  endfor
  let s:lines = getline(1, '$')
endfunction

" Updates the instance u_{name}: [its lines without blanks, what it says and shows]; the
" buffer is as before then.
function! s:update(name, ...) abort
  if a:0
    call setline(1, a:1)
    call deletebufline('%', len(a:1) + 1, '$')
    call cavim#lsp#wait_parsed(bufnr('%'), 10000)
  endif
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

" ── ports ────────────────────────────────────────────────────────────────
call s:open('[]')
let s:dft = '\.scan_i stays: the module may have it under `ifdef DFT, from a macro or an `include, look there'
for [s:name, s:said] in [
      \ ['inc', s:dft],
      \ ['macro', s:dft],
      \ ['both', '\.scan_i stays: the module has it under `ifdef DFT, put the connection under the same `ifdef by hand'],
      \ ['front', '\.scan_i stays: the module has it under `ifdef DFT, put the connection under the same `ifdef by hand'],
      \ ]
  let [s:text, s:all] = s:update(s:name)
  call TMatch(s:text, ' \.scan_i(scan), ', s:name . ': the connection stays')
  call TMatch(s:text, '/\*CVstale:\.old_i(scan)\*/', s:name . ': the port that is gone is taken out')
  call TMatch(s:all, s:said, s:name . ': and it is said')
  call TMatch(s:all, 'stale port \.old_i', s:name . ': stale')
  call TFalse(s:all =~# 'stale port \.scan_i\|\.old_i stays\|could not be read', s:name . ': no more than that')
endfor
" No text to look into: nothing is taken out.
let [s:text, s:all] = s:update('lost')
call TMatch(s:text, ' \.scan_i(scan), \.old_i(scan), ', 'lost: both stay')
call TMatch(s:all, '\.scan_i, \.old_i stay: the module may have them under a condition in `LOST_PORTS, look there', 'lost: and it is said why')

" The names that a macro makes from its argument, with and without a condition.
let s:more = map(copy(s:lines), 'substitute(v:val, "^  k_both u_both (", "&\n    .s_data_i (scan),\n    .t_data_i (scan),\n    .t_gone_i (scan),", "")')
let [s:text, s:all] = s:update('both', split(join(s:more, "\n"), "\n"))
call TMatch(s:text, ' \.s_data_i(scan), \.t_data_i(scan), /\*CVstale:\.t_gone_i(scan)\*/', 'both: only the one that is gone')
call TMatch(s:all, '\.t_data_i stays: the module may have it under `ifdef DFT, from a macro', 'both: .t_data_i has the condition')
call TMatch(s:all, '+ \.s_ready_o()', 'both: what the macro brings without a condition is added')
call TFalse(s:all =~# '\.s_\w* \(may be\|stay\)', 'both: and has none')

" ── parameters ───────────────────────────────────────────────────────────
for [s:name, s:said] in [
      \ ['body', '\.D stays: the module has it under `ifdef DFT, put the value under the same `ifdef by hand'],
      \ ['body95', '\.D stays: the module has it under `ifdef DFT, put the value under the same `ifdef by hand'],
      \ ['param', '\.D stays: the module may have it under `ifdef DFT, from a macro or an `include, look there'],
      \ ['name', '\.D stays: the module may have it under `ifdef DFT, from a macro or an `include, look there'],
      \ ]
  let [s:text, s:all] = s:update(s:name)
  call TMatch(s:text, '#( \.A(1), \.D(8)', s:name . ': the value stays')
  call TMatch(s:text, '/\*CVstale:\.F(9)\*/', s:name . ': one that is no parameter does not (one of a function neither)')
  call TMatch(s:all, s:said, s:name . ': and it is said')
  call TFalse(s:all =~# 'stale parameter \.D\|\.F stays', s:name . ': no more than that')
endfor

" An `include file of the body: a name that is no parameter there does not count.
let [s:text, s:all] = s:update('files')
call TMatch(s:text, '#( \.A(1), /\*CVstale:\.B(5)\*/ /\*CVstale:\.D(8)\*/ /\*CVstale:\.F(9)\*/ \.G(6), \.H(7) )', 'files: only those with a condition stay')
call TMatch(s:all, '\.G stays: the module may have it under a condition in `include "body\.svh", look there', 'files: a parameter under an `ifdef in the file')
call TFalse(s:all =~# '\.[BDF] stay\|stale parameter \.[AGH]', 'files: no more than that')

" ── a macro that the file of the module always defines ───────────────────
" The port is always there, or never: no `ifdef at the instance, where it may be undefined.
let [s:text, s:all] = s:update('loc')
call TMatch(s:text, '\.scan_i()', 'loc: the new port is written')
call TMatch(s:text, '/\*CVstale:\.old_i(scan)\*/ \.test_i(scan), ', 'loc: one under another `ifdef stays')
call TMatch(s:text, '\.dft_i(scan), ', 'loc: and one under that alone')
for s:name in ['test', 'dft']
  call TMatch(s:all, '\.' . s:name . '_i stays: the module has it under `ifdef DFT, put', 'loc: .' . s:name . '_i with that one alone')
endfor
call TFalse(s:all =~# 'USE_LOC', 'loc: no advice for its own macro')
let [s:text, s:all] = s:update('neg')
call TMatch(s:text, '/\*CVstale:\.scan_i(scan)\*/', 'neg: a port that is never there is stale')
call TFalse(s:all =~# 'USE_LOC', 'neg: no advice for its own macro')
" (Where the instance stands under `ifndef of that macro the others keep their condition.)
let s:more = map(copy(s:lines), 'v:val =~# "^  k_loc u_loc (" ? "`ifndef USE_LOC\n" . v:val : v:val =~# "^  k_files #(" ? "`endif\n" . v:val : v:val')
let [s:text, s:all] = s:update('loc', split(join(s:more, "\n"), "\n"))
call TMatch(s:text, ' \.dft_i(scan), ', 'loc: under `ifndef of its macro .dft_i stays')

" ── the last item of a branch, without a comma ───────────────────────────
let [s:text, s:all] = s:update('last')
call TMatch(s:text, '#( \.A(1), \.D(8) /\*CVstale:\.F(9)\*/ )', 'last: the value stays')
call TMatch(s:text, ' \.scan_i(scan), /\*CVstale:\.old_i(scan)\*/ \.func_i(scan), ', 'last: the connection stays')
call TMatch(s:all, '\.scan_i stays: the module has it under `ifdef DFT, put', 'last: and it is said')
call TMatch(s:all, '\.D stays: the module has it under `ifdef DFT, put', 'last: of the parameter, too')

" ── a macro that is defined for one version of the module only ───────────
let [s:text, s:all] = s:update('twice')
call TMatch(s:text, ' \.scan_i(scan), /\*CVstale:\.old_i(scan)\*/ /\*CVstale:\.never_i(scan)\*/', 'twice: the other version has .scan_i, none has .never_i')
call TMatch(s:all, '\.scan_i stays: the module has it under `ifdef FPGA `ifndef ASIC_ONLY', 'twice: and it is said')

" ── an `include file of the body, what is not a plain parameter in it ────
let [s:text, s:all] = s:update('brings')
call TMatch(s:text, '#( \.A(1), \.D(8), /\*CVstale:\.F(9)\*/ /\*CVstale:\.G(6)\*/ \.H(7), \.K(3) )', 'brings: a macro, and one behind a covergroup')
call TMatch(s:all, '\.D, \.H stay: the module may have them under a condition in `include "brings\.svh", look there', 'brings: and it is said')
call TMatch(s:all, '\.K stays: the module may have it under a condition in `include "late\.svh", look there', 'brings: its macro is taken away before that file')

" ── a new port ───────────────────────────────────────────────────────────
call s:open('["DFT"]')
let s:less = filter(copy(s:lines), 'v:val !~# "\\.\\(scan\\|old\\)_i"')
for s:name in ['inc', 'macro']
  let [s:text, s:all] = s:update(s:name, s:less)
  call TFalse(s:text =~# 'scan_i', s:name . ': not written without its condition')
  call TMatch(s:all, '\.scan_i may be under `ifdef DFT in the module, from a macro or an `include: connect it by hand under the same condition', s:name . ': and it is said')
endfor
let [s:text, s:all] = s:update('macro')
call TMatch(s:text, ' \.scan_i(scan), /\*CVstale:\.old_i(scan)\*/', 'macro: with the define only the one that is gone')
let [s:text, s:all] = s:update('last', s:less)
call TFalse(s:text =~# 'scan_i', 'last: not written without its condition')
call TMatch(s:all, '\.scan_i is under `ifdef DFT in the module', 'last: and it is said')

" ── the note of a new instance ───────────────────────────────────────────
function! s:inst(module) abort
  messages clear
  call cavim#config_set({'test_selects': [0], 'test_confirms': []})
  call cursor(line('$') - 1, 1)
  execute 'CvInst' a:module
  let l:said = join(filter(split(execute('messages'), "\n"), 'v:val =~# "Inst"'), "\n")
  silent %delete _
  call setline(1, s:lines)
  call cavim#lsp#wait_parsed(bufnr('%'), 10000)
  return l:said
endfunction
call TEqual(s:inst('k_own'), '', 'no advice for a macro that the file of the module always defines')
call TMatch(s:inst('k_guard'), 'put \.scan_i under `ifdef DFT by hand', 'a file in `ifndef GUARD_SV: the note as without')
let s:note = s:inst('k_both')
call TMatch(s:note, 'put \.scan_i under `ifdef DFT by hand', 'both: the port under the `ifdef')
call TMatch(s:note, 'check \.t_data_i, \.t_ready_o, maybe under `ifdef DFT', 'both: those that the macro brings there')
call TFalse(s:note =~# '\.s_', 'both: not those without a condition')
call s:open('["FPGA"]')
call TMatch(s:inst('k_self'), 'check \.lock_i, under `ifdef USE_PLL that its file defines itself', 'a macro that the file defines under a condition')

" ── nothing to read ──────────────────────────────────────────────────────
call TEqual(cavim#inst#places(['module a (', '  input b', ');', 'endmodule']), [], 'no `ifdef: no places')
call TEqual(cavim#inst#header('k_plain', ['clk_i', 'q_o']), {}, 'a file without `ifdef: no list')

" ── a large file with an `ifdef ──────────────────────────────────────────
silent %bwipeout!
let s:dir = TCopyFixture('port_brought')
call writefile(['module k_net (', '  input a_i,', '`ifdef DFT', '  input VPWR,', '`endif', '  output y_o', ');']
      \ + map(range(60000), 'printf("  AND2X1 U%d (.A(n%d), .B(n%d), .Y(n%d));", v:val, v:val, v:val + 1, v:val + 2)') + ['endmodule'], s:dir . '/net.v')
call writefile(['module k_long (', '`ifdef DFT', '  input logic scan_i,', '`endif']
      \ + map(range(1000), 'printf("  input  logic [31:0] p%d_i, // word %d", v:val, v:val)') + ['  output logic y_o', ');', 'endmodule'], s:dir . '/long.sv')
call writefile(['module k_regs (', '`ifdef DFT', '  input scan_i,', '`endif', '  input clk_i', ');', '  `include "regs.vh"', 'endmodule'], s:dir . '/regs.v')
call writefile(flattennew(map(range(250), '["`ifdef C" . v:val] + map(range(40), "\"`define R" . v:val . "_\" . v:val . \" (`BASE + 1)\"") + ["`endif"]')), s:dir . '/inc/regs.vh')
call writefile(['net.v', 'long.sv', 'regs.v'], s:dir . '/design.f', 'a')
execute 'edit' fnameescape(s:dir . '/top.sv')
call TTrue(TWaitForServer(), 'server ready')
for s:i in range(300)
  if len(cavim#inst#modules('k_net')) && len(cavim#inst#modules('k_long')) && len(cavim#inst#modules('k_regs'))
    break
  endif
  sleep 100m
endfor
" The time as so many searches through the file: about 20 now, 70 with one pattern for all words of the body.
let s:net = readfile(s:dir . '/net.v')
let s:start = reltime()
for s:i in range(45)
  call match(s:net, '\Cnowhere')
endfor
let s:max = reltimefloat(reltime(s:start))
let s:start = reltime()
let s:header = cavim#inst#header('k_net', ['a_i', 'y_o'])
let s:took = reltimefloat(reltime(s:start))
call TEqual(s:header.ports, {'a_i': [[]], 'VPWR': [[['DFT', 1]]], 'y_o': [[]]}, 'netlist: its ports')
call TTrue(s:took < s:max, printf('netlist: read in %.2f s, at most %.2f', s:took, s:max))
" The lines of script that run for each port of a long list.
let s:log = s:dir . '/profile.txt'
execute 'profile start' fnameescape(s:log)
profile func *
let s:header = cavim#inst#header('k_long', ['y_o'])
profile dump
profile stop
call TEqual(len(s:header.names), 1002, 'long list: its ports')
let s:ran = 0
for s:line in readfile(s:log)
  let s:ran += s:line =~# '^\s*\d\+\s\+[0-9. ]\{10,}' ? str2nr(s:line) : 0
endfor
call TTrue(s:ran > 1000 && s:ran < 180000, 'long list: lines of script run: ' . s:ran)
" A long `include file in the body.
let s:start = reltime()
let s:header = cavim#inst#header('k_regs', ['clk_i'], ['D'])
let s:under = cavim#inst#under(get(s:header, 'params', {}), 'D', [])
let s:took = reltimefloat(reltime(s:start))
call TEqual([len(get(get(s:header, 'params', {}), 'files', [])), s:under.text], [1, ''], 'long file: read, and it has no parameter')
call TTrue(s:took < 3, printf('long file: read in %.2f s', s:took))
call TDone('test_update_brought')

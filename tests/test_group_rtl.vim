" What :ConnectGroup and :ExportGroup write compiles in every `ifdef
" configuration and keeps its widths, on
" group_rtl.
execute 'source' fnameescape(expand('<sfile>:p:h') . '/lib.vim')
set nomore hidden noswapfile

let s:dir = TCopyFixture('group_rtl')
let s:chip = s:dir . '/chip.sv'
let s:orig = readfile(s:chip)

function! s:in(file, module) abort
  execute 'edit' fnameescape(s:dir . '/' . a:file)
  call cursor(1, 1)
  call TTrue(search('^module ' . a:module . '\>', 'cW') > 0, a:module . ' is there')
endfunction

function! s:run(command, confirms, ...) abort
  call cavim#config_set({'test_confirms': copy(a:confirms), 'test_selects': a:0 ? copy(a:1) : []})
  let g:cavim_last_confirm_preview = []
  messages clear
  execute a:command
  let s:preview = join(g:cavim_last_confirm_preview, "\n")
  return execute('messages')
endfunction

function! s:undo(tag) abort
  call s:run('ConnectUndo', [1])
  silent wall
  call TEqual(readfile(s:chip), s:orig, a:tag . ': undone')
endfunction

" Errors and wrong port widths of the files on disk.
function! s:compile(tag, options) abort
  silent! wall
  if executable('iverilog')
    let l:out = systemlist('cd ' . shellescape(s:dir) . ' && iverilog -g2012 -Wall -I. ' . a:options . ' -o /dev/null -f design.f')
    call TEqual(filter(l:out, 'v:val =~# "error\\|expects"'), [], a:tag . ': compiles with ' . a:options)
  endif
endfunction

if !executable('iverilog')
  call TNote('compile checks SKIPPED (no iverilog)')
endif
execute 'edit' fnameescape(s:chip)
call TTrue(TWaitForServer(), 'server ready')
sleep 750m

" ── 3: the width's localparam comes from an `include in the body ─────────
call s:in('chip.sv', 'SIZED')
call s:run('ConnectGroup U_GEN.out U_SINK.in isp', [1])
call TEqual(getline(line('.'), line('.') + 5), [
      \ 'module SIZED (input wire clk);',
      \ '`include "sizes.vh" // widths',
      \ '  wire [CW-1:0] isp_data;',
      \ '  wire isp_valid;',
      \ '',
      \ '  GEN #(.W(CW)) U_GEN (.clk(clk), .out_data(isp_data), .out_valid(isp_valid));'], '03: declared after the `include line')
call TFalse(s:preview =~# 'fixed width', '03: nothing is a fixed number')
call s:compile('03', '-s CHIP')
call s:undo('03')

" ── 9: every width that stays a number is announced ──────────────────────
call s:in('chip.sv', 'WIDE')
call s:run('ConnectGroup U_GEN.pix U_SINK.spix isp', [1])
call TMatch(s:preview, 'fixed width (a macro, package or function sets it): mac\n', '09: only the macro is a number')
let s:text = join(getline(1, '$'), "\n")
call TMatch(s:text, 'wire \[pk::twice(QQ)-1:0\] isp_fun;', '09: function of a parameter')
call TMatch(s:text, 'wire \[pk::KW-1:0\] isp_pkg;', '09: package constant')
call TMatch(s:text, 'wire \[7:0\] isp_mac;', '09: number for the macro')
call TMatch(s:text, 'wire \[6:0\] isp_num;', '09: a number is a number')
call s:compile('09', '-s WIDE -PWIDE.QQ=9')
call s:undo('09')

" ── 12, 18: `ifdef, and comments behind the tokens ───────────────────────
call s:in('chip.sv', 'OFF')
let s:msg = s:run('ConnectGroup U_GEN.out U_SINK.in isp', [1])
call TMatch(s:preview, 'out_valid -> .*\[\.out_valid is connected in another `ifdef configuration\]', '12: a second .out_valid()')
call TMatch(s:preview, 'out_data -> .*\[U_SINK has every connection inside `ifdef', '12: no comma is right')
call TMatch(s:msg, 'selected conflicts, nothing changed', '12: refused')
call TMatch(s:preview, 'Not applied: 2 selected fields have conflicts\. Leave them out: \[m\] Members', '12: said in the preview')
call TEqual(getline(1, '$'), s:orig, '12: nothing written')
" The refusal stays in the preview, where the safe fields can be chosen.
call s:run('ConnectGroup U_GEN.out U_PLAIN.in isp', [1, 2, 1], [1, 0])
call TTrue(getline(1, '$') !=# s:orig, '12: the safe fields after a refusal')
call s:undo('12 after a refusal')
" The field that no configuration has a problem with.
call s:run('ConnectGroup U_GEN.out U_PLAIN.in isp', [2, 1], [1, 0])
let s:at = search('^module OFF', 'nw')
call TEqual(getline(s:at, s:at + 24), [
      \ 'module OFF (input wire clk); // three configurations',
      \ '`ifdef NARROW',
      \ '  localparam OW = 2; // narrow',
      \ '`else',
      \ '  localparam OW = 6; // wide',
      \ '`endif // OW',
      \ '  wire [OW-1:0] isp_data;',
      \ '',
      \ '  GEN #(.W(OW)) U_GEN ( // generator',
      \ '    .out_data(isp_data),',
      \ '`ifdef DBG',
      \ '    .out_valid(),',
      \ '`endif',
      \ '    .clk(clk)',
      \ '  );',
      \ '  SINK #(.W(OW)) U_SINK ( // sink',
      \ '`ifdef FPGA',
      \ '    .clk(clk)',
      \ '`endif',
      \ '  );',
      \ '  SINK #(.W(OW)) U_PLAIN ( // plain',
      \ '    .clk(clk),',
      \ '    .in_data(isp_data)',
      \ '  );',
      \ 'endmodule'], '12, 18: behind the `endif, comments stay on their lines')
for s:d in ['', '-DDBG ', '-DFPGA ', '-DNARROW ', '-DSCAN ']
  call s:compile('12', s:d . '-s CHIP')
endfor
call s:undo('12')
" The header line keeps its comment too.
call s:in('mid.sv', 'WRAP')
call s:run('ExportGroup U_GEN.out isp', [1])
let s:at = search('^module WRAP', 'nw')
call TEqual(getline(s:at, s:at + 5), [
      \ 'module WRAP ( // wrapper',
      \ '    input wire clk,',
      \ '    output wire [3:0] isp_data,',
      \ '    output wire isp_valid',
      \ ');',
      \ '  GEN U_GEN (.clk(clk), .out_data(isp_data), .out_valid(isp_valid));'], '18: new ports behind the last one')
call s:run('ConnectUndo', [1])
silent wall
call s:in('chip.sv', 'WIDE')
call setline('.', getline('.') . ' // wide top')
call s:run('ConnectGroup U_GEN.out U_SINK.in isp', [1])
let s:at = search('^module WIDE', 'nw')
call TEqual(getline(s:at, s:at + 1), [
      \ 'module WIDE #(parameter QQ = 3) (input wire clk); // wide top',
      \ '  wire [3:0] isp_data;'], '18: new wires below the header''s comment')
call s:run('ConnectUndo', [1])
call setline(search('^module WIDE', 'nw'), 'module WIDE #(parameter QQ = 3) (input wire clk);')
silent wall
call TEqual(readfile(s:chip), s:orig, '18: undone')
" A port list that only another configuration has.
let s:mid = readfile(s:dir . '/mid.sv')
call s:in('mid.sv', 'LEAFY')
call TMatch(s:run('ExportGroup U_GEN.out isp', [1]), 'LEAFY has a port list that is empty in another `ifdef configuration', '12: no comma is right in a port list')
call TEqual([g:cavim.test_confirms, getline(1, '$')], [[1], s:mid], '12: refused before the preview')

" The localparam, both instances: all in one branch.  A member select in the
" other one is no connection.
call s:in('chip.sv', 'REGION')
call s:run('ConnectGroup U_GEN.out U_SINK.in isp', [1])
call TMatch(s:preview, '2/2 selected, 0 conflicts', '12: U_PRE.out_valid is not .out_valid()')
call TFalse(s:preview =~# 'fixed width', '03: the width is known in the branch')
let s:at = search('^module REGION', 'nw')
call TEqual(getline(s:at + 2, s:at + 5), ['`ifndef STUB', '  localparam RW = 12;', '  wire [RW-1:0] isp_data;', '  wire isp_valid;'],
      \ '03: declared in the branch')
for s:d in ['', '-DDBG ', '-DSTUB ']
  call s:compile('03', s:d . '-s CHIP')
endfor
call s:undo('03')
" An end outside the branch: no place there has the localparam for both.
call s:run('ConnectGroup U_GEN.out U_FAR.in isp', [1])
call TMatch(s:preview, 'fixed width (its parameters are not visible at the declaration): data\n', '03: outside the branch')
call TEqual(getline(s:at, s:at + 1), ['module REGION (input wire clk);', '  wire [11:0] isp_data;'], '03: in every configuration')
call s:undo('03')

" ── 2: a testbench that connects by position ─────────────────────────────
call s:in('chip.sv', 'CHIP')
let s:msg = s:run('ConnectGroup U_MID.U_GEN.out U_SINK.in isp', [1])
call TMatch(s:msg, 'ConnectGroup: write \.port(signal) first: MID is connected by position at .*tb\.sv:4, new ports would shift its connections', '02: named')
call TEqual([g:cavim.test_confirms, getline(1, '$')], [[1], s:orig], '02: refused before the preview')
call s:in('mid.sv', 'MID')
call TMatch(s:run('ExportGroup U_GEN.out isp', [1]), 'MID is connected by position', '02: ExportGroup too')
call TEqual(getline(1, '$'), s:mid, '02: nothing written')
call writefile(map(readfile(s:dir . '/tb.sv'), 'substitute(v:val, "(clk, 4''h3, b)", "(.clk(clk), .a(4''h3), .b(b))", "")'), s:dir . '/tb.sv')
" The server sees the new testbench within its look at the files (2 s).
let s:n = 0
while s:run('ExportGroup U_GEN.out isp', [0]) =~# 'by position' && s:n < 100
  sleep 100m
  let s:n += 1
endwhile
call TMatch(s:preview, 'new ports of MID stay open at 2 other instance(s)', '02: allowed when it has names')

" ── 11: a module with an interface port ──────────────────────────────────
call s:in('bus.sv', 'HAS_IF')
let s:bus = getline(1, '$')
call s:run('CvImpact GATED', [])
call TEqual(getloclist(0, {'title': 1}).title, 'CvImpact GATED [current] 1/1 instances affected', '11: complete')
call TEqual(map(getloclist(0), 'v:val.text'), ['CHIP.U_HAS_IF.U_GATED  MISSING PORT  out_data output logic[3:0]'], '11: the ordinary port')
lclose
call s:run('ConnectGroup U_GATED.out U_SINK.in isp', [2, 1], [1, 0])
call TMatch(join(getline(1, '$'), "\n"), 'wire \[3:0\] isp_data;.*GATED U_GATED (\.clk(clk), \.ctl(i_ctl), \.out_data(isp_data));', '11: connected')
call s:run('ConnectUndo', [1])
call TEqual(getline(1, '$'), s:bus, '11: undone')
silent! wall

" ── 1: an edited header counts, also after it was saved ──────────────────
call s:run('CvImpact! SINK', [])
execute 'edit' fnameescape(s:dir . '/defs.vh')
setfiletype verilog
let s:defs = bufnr('%')
call s:in('chip.sv', 'WIDE')
let s:n = 0
while !cavim#lsp#is_attached(s:defs) && s:n < 100
  sleep 50m
  let s:n += 1
endwhile
call setbufline(s:defs, 3, '`define PIX_W 12')
call s:run('ConnectGroup U_GEN.pix U_SINK.spix isp', [0])
call TMatch(s:preview, 'pix_mac -> isp_mac -> \S* (logic\[11:0\])', '01: unsaved header')
call s:run('CvImpact SINK', [])
call TMatch(join(map(getloclist(0), 'v:val.text'), "\n"), 'U_WIDE\.U_SINK  WIDTH  spix_mac 8 -> 12 bits', '01: against the baseline')
lclose
silent wall
call s:run('ConnectGroup U_GEN.pix U_SINK.spix isp', [1])
call TMatch(join(getline(1, '$'), "\n"), 'wire \[11:0\] isp_mac;', '01: saved header')
call s:run('CvImpact SINK', [])
call TMatch(join(map(getloclist(0), 'v:val.text'), "\n"), 'U_WIDE\.U_SINK  WIDTH  spix_mac 8 -> 12 bits', '01: against the baseline, saved')
lclose
call s:compile('01', '-s CHIP')
call s:undo('01')
call TDone('test_group_rtl')

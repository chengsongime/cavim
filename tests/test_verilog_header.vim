" *.h of a Verilog project (OpenC910's cpu_cfig.h: `define lines, listed in the
" filelist) open as Verilog, with the server; C and C++ headers stay as Vim has them.
execute 'source' fnameescape(expand('<sfile>:p:h') . '/lib.vim')
set nomore
let s:dir = tempname()
call mkdir(s:dir . '/rtl', 'p')
call writefile(['`ifndef CFG_H', '`define CFG_H', '`define DATA_W 16', '`ifdef FPGA', '`define SLOW 1', '`endif', '`endif'], s:dir . '/rtl/cfg.h')
call writefile(['module top(input wire [`DATA_W-1:0] i_a, output wire [`DATA_W-1:0] o_a);', '    assign o_a = i_a;', 'endmodule'], s:dir . '/rtl/top.v')
call writefile(['rtl/cfg.h', 'rtl/top.v'], s:dir . '/design.f')
call writefile(['[design]', 'vcode = "design.f"', '[format]', 'enable_format_on_save = true'], s:dir . '/lazyverilog.toml')
execute 'cd' fnameescape(s:dir)
let s:licence = ['/*Copyright 2021 Someone', '#not code', '`define NOR_THIS 1', '*/', '', '// a line', '']

let s:n = 0
function! s:ft(lines) abort
  let s:n += 1
  let l:f = s:dir . '/h' . s:n . '.h'
  call writefile(a:lines, l:f)
  execute 'edit' fnameescape(l:f)
  return &filetype
endfunction
for s:l in ['`define YEAR 4''b0010', '  `ifdef FPGA', '`ifndef CFG_H', '`include "x.h"', '`timescale 1ns/1ps',
      \ 'parameter W = 8;', 'localparam [3:0] ST_IDLE = 4''d0;', 'wire [7:0] w_a;', 'input signed [3:0] i_a;',
      \ 'assign o_a = i_a;', 'module m (', 'module m #(parameter W = 8) ();', "`define CRLF 1\r"]
  call TEqual(s:ft([s:l]), 'verilog', s:l)
  call TEqual(s:ft(s:licence + [s:l]), 'verilog', s:l . ' (below the licence)')
endfor
call TEqual(s:ft(['/* a */ /* b', 'c */ `define X 1']), 'verilog', 'code after a comment')
let s:c = s:ft(['#ifndef X_H', '#define X_H', '#endif'])
call TTrue(index(['c', 'cpp'], s:c) >= 0, 'a C header is what Vim says: ' . s:c)
for s:l in [['#ifndef X_H', '`define X 1'], ['#pragma once', 'module m (', 'endmodule'], ['typedef struct { int a; } t;'],
      \ ['extern int parameter;'], ['int input[3];'], ['reg_t reg;'], ['wire x;'], ['void assign(int a, int b);'], [''],
      \ ['module;'], ['// `define X 1'], ['/* never closed', '`define X 1'], ['struct reg *wire;', 'assign a = b;'],
      \ repeat(['// x'], 299) + ['int a;', '`define X 1']]
  call TTrue(index(['verilog', 'systemverilog'], s:ft(s:l)) < 0, string(s:l[:1]) . ' is not Verilog')
  call TEqual(maparg('gd', 'n'), '', string(s:l[:1]) . ': none of our keys')
endfor
call TEqual(exists('#cavim_header#BufWritePre#<buffer>'), 0, 'nor our autocommands')

" ---- in a project: the server, dimmed text, format on save ----
edit rtl/cfg.h
call TEqual(&filetype, 'verilog', 'cfg.h')
call TTrue(TWaitForServer(), 'the server is attached')
call TEqual(maparg('gd', 'n'), ':LspGotoDefinition<CR>', 'our keys')
call search('DATA_W')
let s:r = {}
for s:i in range(100)
  let s:r = cavim#lsp#rpc('textDocument/hover', {'textDocument': {'uri': cavim#lsp#buffer_uri()},
        \ 'position': {'line': line('.') - 1, 'character': col('.')}}, {})
  if string(s:r) =~# 'DATA_W' | break | endif
  sleep 100m
endfor
call TMatch(string(s:r), 'DATA_W', 'it answers a hover')
for s:e in ['BufEnter', 'TextChanged', 'BufWritePre', 'CompleteDone']
  call TEqual(exists('#cavim_header#' . s:e . '#<buffer>'), 1, s:e . ': as for *.vh')
endfor
for s:i in range(100)
  if !empty(prop_list(5)) | break | endif
  sleep 50m
endfor
call TEqual(map(prop_list(5), 'v:val.type'), ['CavimInactive'], 'the branch of an undefined macro is dimmed')
set filetype=systemverilog
call prop_clear(1, line('$'))
call cavim#preproc#refresh_all()
for s:i in range(100)
  if !empty(prop_list(5)) | break | endif
  sleep 50m
endfor
call TEqual(map(prop_list(5), 'v:val.type'), ['CavimInactive'], 'also as SystemVerilog')
set filetype=verilog
call setline(3, '`define DATA_W 16   ')
write
call TEqual(getline(3), '`define DATA_W 16', 'formatted on save, as the project asks')

" ---- include files named *.vi and *.vinc (Vortex's HardFloat_consts.vi) ----
for s:e in ['vi', 'vinc']
  call writefile(['/* no code */', '`define DATA_W 16', '`ifdef FPGA', '`define SLOW 1', '`endif'], s:dir . '/rtl/consts.' . s:e)
  execute 'edit rtl/consts.' . s:e
  call TEqual(&filetype, 'verilog', '*.' . s:e)
  call TTrue(TWaitForServer(), '*.' . s:e . ': the server is attached')
  call TEqual(exists('#cavim_header#BufWritePre#<buffer>'), 1, '*.' . s:e . ': as for *.vh')
  for s:i in range(100)
    if !empty(prop_list(4)) | break | endif
    sleep 50m
  endfor
  call TEqual(map(prop_list(4), 'v:val.type'), ['CavimInactive'], '*.' . s:e . ': a branch left out is dimmed')
endfor
edit rtl/cfg.h
set filetype=c
call TEqual(exists('#cavim_header#BufWritePre#<buffer>'), 0, ':set filetype=c ends them')
call TDone('test_verilog_header')

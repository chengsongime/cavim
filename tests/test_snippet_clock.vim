" The clocked snippets take the clock and the reset of the module: those of the
" block above the cursor, else the first ones among its inputs.
execute 'source' fnameescape(expand('<sfile>:p:h') . '/lib.vim')
call TEqual(cavim#extras#state('vim-vsnip'), 'loaded', 'vim-vsnip loaded')
new
setfiletype systemverilog

" [what, lines above the cursor, [clock, reset]]
for [s:what, s:lines, s:want] in [
      \ ['nothing known', ['module M (', '  input logic a', ');'], ['clk', 'rst_n']],
      \ ['APB names', ['module M (', '  input  logic pclk,', '  input  logic presetn,', '  input logic [3:0] a', ');'], ['pclk', 'presetn']],
      \ ['a gate is no clock', ['module M (', '  input clk_en,', '  input wire clk_i, // clk', '  input wire rst_ni', ');'], ['clk_i', 'rst_ni']],
      \ ['two clocks: the first', ['module M (', '  input logic wr_clk, wr_rst_n,', '  input logic rd_clk, rd_rst_n', ');'], ['wr_clk', 'wr_rst_n']],
      \ ['two clocks: as the block above', ['module M (', '  input logic wr_clk, wr_rst_n,', '  input logic rd_clk, rd_rst_n', ');',
      \   'always_ff @(posedge rd_clk or negedge rd_rst_n)', '  a <= b;'], ['rd_clk', 'rd_rst_n']],
      \ ['rst_in is active high', ['module M (', '  input logic clk, rst_in', ');'], ['clk', 'rst_n']],
      \ ['reset_in is active high', ['module M (', '  input logic clk, reset_in', ');'], ['clk', 'rst_n']],
      \ ['rst_main is active high', ['module M (', '  input logic clk, rst_main', ');'], ['clk', 'rst_n']],
      \ ['sw_rst_in is active high', ['module M (', '  input logic clk, sw_rst_in', ');'], ['clk', 'rst_n']],
      \ ['reset_btn is active high', ['module M (', '  input logic clk, reset_btn', ');'], ['clk', 'rst_n']],
      \ ['rst_ni is active low', ['module M (', '  input logic clk, rst_in, rst_ni', ');'], ['clk', 'rst_ni']],
      \ ['rstn is active low', ['module M (', '  input logic clk, rst_in, rstn', ');'], ['clk', 'rstn']],
      \ ['resetn is active low', ['module M (', '  input logic clk, rst_in, resetn', ');'], ['clk', 'resetn']],
      \ ['aresetn is active low', ['module M (', '  input logic clk, rst_in, aresetn', ');'], ['clk', 'aresetn']],
      \ ['rst_an is active low', ['module M (', '  input logic clk, rst_in, rst_an', ');'], ['clk', 'rst_an']],
      \ ['rst_n_i is active low', ['module M (', '  input logic clk, rst_in, rst_n_i', ');'], ['clk', 'rst_n_i']],
      \ ['rst_core_n is active low', ['module M (', '  input logic clk, rst_in, rst_core_n', ');'], ['clk', 'rst_core_n']],
      \ ['rstn_i is active low', ['module M (', '  input logic clk, rst_in, rstn_i', ');'], ['clk', 'rstn_i']],
      \ ['rst_n_in is active low', ['module M (', '  input logic clk, rst_in, rst_n_in', ');'], ['clk', 'rst_n_in']],
      \ ['an enable beside it', ['module M (', '  input logic clk, rst_n_sync_en, resetn', ');'], ['clk', 'resetn']],
      \ ['not the module above', ['module A (input logic pclk);', 'always_ff @(posedge pclk) a <= b;', 'endmodule', 'module M (', '  input aclk,', '  input aresetn', ');'], ['aclk', 'aresetn']],
      \ ]
  silent %delete _
  call setline(1, s:lines + [''])
  call cursor('$', 1)
  call TEqual(cavim#extras#clock(), s:want, s:what)
endfor

" The body of ffar.
let s:lib = json_decode(join(readfile(g:cv_root . '/snippets/systemverilog.json'), "\n"))
call vsnip#anonymous(join(s:lib.ffar.body, "\n"))
call feedkeys("\<Esc>", 'xt')
call TTrue(search('^always_ff @(posedge aclk or negedge aresetn) begin$', 'nw') > 0, 'ffar: ' . string(getline(1, '$')))
call TTrue(search('if (!aresetn) begin', 'nw') > 0, 'the reset again in the body')
call TDone('test_snippet_clock')

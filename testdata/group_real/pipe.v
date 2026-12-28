`timescale 1ns/1ps
module STR_SRC #(parameter W = 8) (input clk, output out_valid, input out_ready, output [W-1:0] out_data);
assign out_valid = out_ready;
assign out_data = {W{out_ready}};
endmodule

module STR_DST #(parameter W = 8) (input clk, input in_valid, output in_ready, input [W-1:0] in_data);
assign in_ready = in_valid & ^in_data;
endmodule

// A width computed by the module's own function has no name in the parent.
module FN_SRC #(parameter W = 8) (input clk, output out_valid, input out_ready, output [twice(W)-1:0] out_data);
function integer twice(input integer n); twice = 2 * n; endfunction
assign out_valid = out_ready;
assign out_data = {(2*W){out_ready}};
endmodule

module FN_DST #(parameter W = 8) (input clk, input in_valid, output in_ready, input [twice(W)-1:0] in_data);
function integer twice(input integer n); twice = 2 * n; endfunction
assign in_ready = in_valid & ^in_data;
endmodule

// Three instances, two widths.
module PIPE #(parameter W = 8) (input clk);
STR_SRC #(.W(W)) U_GOOD (.clk(clk));
STR_DST #(.W(W)) U_SINK (.clk(clk));
STR_DST #(.W(8)) U_FIXED (.clk(clk));
FN_SRC #(.W(W)) U_FSRC (.clk(clk));
FN_DST #(.W(W)) U_FDST (.clk(clk));
endmodule

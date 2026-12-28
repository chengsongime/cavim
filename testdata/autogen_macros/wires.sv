`include "defs.vh"
module wires (
    input  wire        clk,
    input  wire [31:0] a,
    output wire [64:0] y
);
    kid #(.N (`WORD)) u_kid (.clk (clk), .a (a[7:0]), .cnt (), .upn (upn), .rdy ());
    arb u_arb (.o (m_data));
    assign coords[0] = a;
    assign coords[1] = ~a;
    assign y = {m_data[7], coords} ^ upn;
endmodule

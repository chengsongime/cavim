module helper (input logic a);
endmodule

module Plain (
    input  logic clk,
    input  logic rst,
    input  logic a,
    output logic y,
    BUS_IF.mst   m
);
assign y = a;
endmodule

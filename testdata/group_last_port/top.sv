module SRC (
    input  logic       clk,
    output logic [7:0] out_data,
    output logic       out_valid
);
    assign out_data  = 8'h00;
    assign out_valid = clk;
endmodule

module W_ALIGN (
    // ---- clocks
    input  logic         clk,
    output logic [31:0]  prdata,  // read data, (all) lanes
    input  logic [7:0]   paddr    // last: (address), bytes
);
    SRC U_SRC (.clk (clk));
endmodule

module W_ONE (input logic clk, output logic [3:0] y);
    SRC U_SRC (.clk (clk));
endmodule

module W_IFDEF (
    input  logic clk
`ifdef SCAN
    ,input logic scan
`endif
);
    SRC U_SRC (.clk (clk));
endmodule

module TOP (
    input logic clk
);
    W_ALIGN U_ALIGN (.clk (clk));
    W_ONE U_ONE (.clk (clk));
    W_IFDEF U_IFDEF (.clk (clk));
endmodule

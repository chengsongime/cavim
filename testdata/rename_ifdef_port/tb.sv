module tb (
`ifdef AHB
    input  logic       hresp,
    output logic       hwrite,
`else
    input  logic       awready,
`endif
    input  logic       clk,
    output logic [1:0] state
);

wrap u_wrap (
    .clk (clk),
    .*
);

endmodule

module tb_line (
    input  logic       clk,
    input  logic       hresp,
    input  logic       awready,
    output logic [1:0] state
);

logic hwrite;
wrap  u_wrap (.clk(clk), .*);

endmodule

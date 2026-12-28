// The bus is a set of ports with AHB, and signals tied to a constant without.
module wrap (
    input  logic       clk,
`ifdef AHB
    input  logic       hresp,
    output logic       hwrite,
`else
    input  logic       awready,
`endif
    output logic [1:0] state
);

`ifndef AHB
logic hresp;
logic hwrite;

assign hresp = 1'b0;
`else
logic awready;

assign awready = 1'b1;
`endif

assign hwrite = clk & ~hresp;
assign state  = {hwrite, awready};

endmodule

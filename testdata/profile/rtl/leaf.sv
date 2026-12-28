`ifndef WIDTH
`define WIDTH 8
`endif
module leaf (
    input  logic [`WIDTH-1:0] i_data,
`ifdef SYNTHESIS
    input  logic              i_scan,
`endif
    output logic [`WIDTH-1:0] o_data
);
assign o_data = ~i_data;
endmodule

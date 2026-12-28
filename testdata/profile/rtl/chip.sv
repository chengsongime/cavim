module chip (
    input  logic [7:0] i_data,
    output logic [7:0] o_data
);
leaf u_leaf (.i_data(i_data), .o_data(o_data));
`ifdef SYNTHESIS
pads u_pads ();
`endif
endmodule

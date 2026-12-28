module top (
    input        i_a,
    output [7:0] o_y
);
`ifdef WIDE
buf8 u_buf (.i_a({8{i_a}}), .o_y(o_y));
`else
buf1 u_buf (.i_a(i_a), .o_y(o_y));
`endif
endmodule

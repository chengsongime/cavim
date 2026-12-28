module src(
    output logic o_data
);
    assign o_data = 1'b1;
endmodule

module dst(
    input  logic i_data
);
endmodule

// Instantiates a module that is in no source file (like E203's
// sirv_gnrl_rrobin in a generate branch that is off).
module wrap(
    input  logic i_clk
);
    ghost u_ghost (.i_clk(i_clk));
endmodule

// Defined but instantiated nowhere.
module lonely(
    input  logic i_x
);
endmodule

module LANE;
    wire a;
    FF u_ff ();
    GATE u_g0 (),
         u_g1 ();
    for (genvar i = 0; i < 2; i++) begin : g
        GATE u_c ();
    end
endmodule
module FF;
endmodule

module MID #(parameter W = 1) ();
    for (genvar i = 0; i < 3; ++i) begin : g_i
        if (W > 2) begin : g_wide
            LEAF #(.W(W * 2)) u_leaf ();
        end else begin : g_narrow
            LEAF #(.W(1)) u_thin ();
        end
    end
    STAGE u_stage ();
    if (W == 0) begin : g_never
        STAGE u_never ();
    end
endmodule
module STAGE;
    for (genvar s = 0; s < 5; ++s) begin : g_s
        LEAF #(.W(s + 1)) u_deep ();
        LEAF #(.W(s + 1)) u_deep2 ();
    end
endmodule
module LEAF #(parameter W = 1) ();
    logic [W-1:0] q;
endmodule

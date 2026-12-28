module SHARED;
    UNIT U_LEAF (
        .in_data(8'h2a),
`ifdef KEEP_DEBUG
        .dbg(),
`endif
        .in_valid(1'b1)
    );
endmodule

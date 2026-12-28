module TOP;
    wire busy_valid;
    assign busy_valid = 1'b0;
    ISP #(.W(12)) U_ISP (
        .out_valid( /* preserve */ ),
        .out_ready(),
        .out_dbg(1'b0)
    );
    ISP U_OTHER();
    DMA #(.W(12)) U_DMA (.in_data(), .in_last());
    DDR U_DDR();
endmodule

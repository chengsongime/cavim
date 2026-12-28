module tb_chip;
    logic q;
    chip u_chip (
        .clk_i(1'b0), .ref_clk_i(1'b0), .rst_ni(1'b1), .jtag_tck_i(1'b0), .jtag_tdi_i(1'b0),
        .jtag_trst_ni(1'b1), .spi_sck_i(1'b0), .tick_i(1'b0), .q_o(q)
    );
endmodule

module chip (
    input  logic clk_i,
    input  logic ref_clk_i,
    input  logic rst_ni,
    input  logic jtag_tck_i,
    input  logic jtag_tdi_i,
    input  logic jtag_trst_ni,
    input  logic spi_sck_i,
    input  logic tick_i,
    output logic q_o
);
    always_ff @(posedge clk_i or negedge rst_ni) begin
        if (!rst_ni) q_o <= 1'b0;
        else         q_o <= tick_i;
    end
endmodule

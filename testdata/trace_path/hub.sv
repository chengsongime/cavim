module SPI_MASTER (
    input  logic clk,
    input  logic start,
    output logic busy
);
    logic cur_st, nxt_st;
    assign nxt_st = start;
    always_ff @(posedge clk) cur_st <= nxt_st;
    assign busy = cur_st;
endmodule

module SENSOR_HUB (
    input  logic clk,
    input  logic start,
    output logic busy
);
    SPI_MASTER U_SPI_MASTER (.clk (clk), .start (start), .busy (busy));
endmodule

module TB_SENSOR_HUB (
    input  logic clk,
    input  logic start,
    output logic busy
);
    SENSOR_HUB U_DUT (.clk (clk), .start (start), .busy (busy));
endmodule

module CROSS import BUS_PKG::*; #(
    parameter int DATA_WIDTH = 8,
    parameter int DEPTH      = DATA_WIDTH * 2,
    parameter     NAME       = "a$b",
    localparam    CNT_WIDTH  = $clog2(DEPTH)
)(
    input  logic                         src_clk,
    input  logic                         src_rst_n,
    input  logic                         src_clk_en,
    input  logic        [DATA_WIDTH-1:0] src_data,
    input  state_t                       src_state,
    input  beat_t                        src_beat,
    input  logic signed [3:0]            src_bias,
    input  logic        [ID_WIDTH-1:0]   src_id,
    input  logic        [7:0]            src_table [4],
    // ---- Destination domain
    input  logic                         dst_clk,
    input  logic                         dst_rst,
    output logic        [CNT_WIDTH-1:0]  dst_cnt,
    output beat_t                        dst_beat,
    inout  wire                          pad
);
parameter DLY = 0.1;
endmodule

module CHIP_TOP(
    input  logic        clk,
    input  logic        rst_n,

    input  logic [1:0]  cfg_mode,
    input  logic [15:0] cfg_div,

    input  logic        in_valid,
    output logic        in_ready,
    input  logic [7:0]  in_data,

    output logic        tx,
    output logic        sts_busy
);

logic       result_valid ;
logic       result_ready ;
logic [7:0] result_data  ;

CORE U_CORE (
    .clk       (clk         ),
    .rst_n     (rst_n       ),

    .cfg_mode  (cfg_mode    ),

    .in_valid  (in_valid    ),
    .in_ready  (in_ready    ),
    .in_data   (in_data     ),

    .out_valid (result_valid),
    .out_ready (result_ready),
    .out_data  (result_data )
);

UART_TX #(
    .DIV_WIDTH (16)
) U_UART (
    .clk      (clk         ),
    .rst_n    (rst_n       ),

    .cfg_div  (cfg_div     ),

    .in_valid (result_valid),
    .in_ready (result_ready),
    .in_data  (result_data ),

    .tx       (tx          )
);

assign sts_busy = !result_ready;

endmodule

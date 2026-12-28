module CORE(
    input  logic       clk,
    input  logic       rst_n,

    input  logic [1:0] cfg_mode,

    input  logic       in_valid,
    output logic       in_ready,
    input  logic [7:0] in_data,

    output logic       out_valid,
    input  logic       out_ready,
    output logic [7:0] out_data
);
parameter DLY = 0.1;

logic       fifo_valid ;
logic       fifo_ready ;
logic [7:0] fifo_data  ;

logic [7:0] result ;

FIFO #(
    .DATA_WIDTH (8),
    .ADDR_WIDTH (4)
) U_FIFO (
    .clk      (clk       ),
    .rst_n    (rst_n     ),

    .wr_valid (in_valid  ),
    .wr_ready (in_ready  ),
    .wr_data  (in_data   ),

    .rd_valid (fifo_valid),
    .rd_ready (fifo_ready),
    .rd_data  (fifo_data )
);

// Sample the mode when a byte leaves the FIFO.
always_comb begin
    case (cfg_mode)
        2'd1: result = fifo_data + 8'd1;
        2'd2: result = fifo_data << 1;
        default: result = fifo_data;
    endcase
end

// Hold both valid and data until the UART accepts the byte.
assign fifo_ready = !out_valid || out_ready;

always_ff @(posedge clk or negedge rst_n) begin
    if (!rst_n) begin
        out_valid <= #DLY 1'b0;
        out_data <= #DLY '0;
    end
    else if (fifo_ready) begin
        out_valid <= #DLY fifo_valid;
        if (fifo_valid) begin
            out_data <= #DLY result;
        end
    end
end

endmodule

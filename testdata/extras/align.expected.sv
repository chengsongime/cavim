module top (
  input wire clk,           // clock
  input wire [7:0] data_in, // payload
  output reg valid          // handshake
);
  localparam WIDTH           = 8;
  localparam [3:0] MODE_IDLE = 4'h3;

  always_ff @(posedge clk) begin
    cnt    <= cnt + 1; // count
    flag_q <= flag_d;
    a       = b;
  end

  fifo #(.DEPTH(4)) u_fifo (
    .clk       (clk    ), // clock
    .rd_en_i   (rd_en  ),
    .full_o    (       ), // unused
    .data_in_i (data_in)
  );
endmodule

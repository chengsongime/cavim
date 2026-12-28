module m_dq (
    input  logic clk_i,
    input  logic rst_ni,
    input  logic start_i,
    output logic done_o
);
  logic done_d, done_q;

  assign done_d = start_i;
  assign done_o = done_q;

  always_ff @(posedge clk_i or negedge rst_ni) begin
    if (!rst_ni) begin
    end else begin
    end
  end
endmodule

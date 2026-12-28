module ff_top (input logic clk, rst_n, input logic [3:0] d, output logic [3:0] o);
  pk::mode_e mode, nxt_mode;
  logic [3:0] cnt, nxt_cnt;
  assign nxt_cnt  = cnt + 4'd1;
  assign nxt_mode = d[0] ? pk::M_A : pk::M_B;
  always_ff @(posedge clk or negedge rst_n) begin
    if (!rst_n) begin
      cnt <= '0;
    end else begin
      cnt[3:0] <= d;
    end
  end
  assign o = cnt ^ 4'(mode);
endmodule

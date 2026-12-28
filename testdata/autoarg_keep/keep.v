module keep (rst_n, // 复位
             clk,   // clock
             `ifdef DBG
             dbg_o,
             `endif
             d, q   // data
            );
  input clk, rst_n;
  input [3:0] d;
  input en;
  output reg [3:0] q;
  `ifdef DBG
  output dbg_o;
  assign dbg_o = q[0];
  `endif
  always @(posedge clk) if (!rst_n) q <= 0; else if (en) q <= d;
endmodule

module top (
    input  logic clk,
    input  logic d,
    output logic q
);
  logic mid;
  /* 数据有效 */ assign mid = d & clk;
  assign q = mid;
endmodule

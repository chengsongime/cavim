module tb;
  reg clk = 0, r = 0, en = 1;
  reg [3:0] d = 5;
  wire [3:0] q;
  keep u (r, clk, d, q, en);
  always #1 clk = ~clk;
  initial begin
    #4 r = 1;
    #4 $display("q=%0d", q);
    $finish;
  end
endmodule

module TOP (input logic clk);
  struct { int x; } pend;
  int level;
  class base;
    struct { int x; } pend;
    int level;
  endclass
  class der extends base;
    function int sum();
      level = pend.x;
      return level;
    endfunction
  endclass
  logic [7:0] q0, q1;
  logic [2:0] q2;
  logic       full;
  RX u_rx (.clk(clk), .q(q0), .full(full));
  TX u_tx (.clk(clk), .q(q1));
  OTHER u_other (.q(q2));
  initial begin
    der d;
    d = new;
    pend.x = 1;
    level  = d.sum() + pend.x;
  end
endmodule

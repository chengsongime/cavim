// Widths of the declarations :Inst and :LvAutoWire wrote into TOP.
module tb;
  logic clk_i = 0;
  TOP u_top (.clk_i(clk_i));
  initial begin
    $display("BITS tl=%0d alert=%0d fill=%0d count=%0d",
             $bits(u_top.tl_o), $bits(u_top.alert_tx_o), $bits(u_top.fill_o),
             $bits(u_top.count_o));
    $finish;
  end
endmodule

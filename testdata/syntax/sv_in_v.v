module tb;
  logic clk;
  initial #10ns clk = 1;
  initial #1step clk = 0;
  wire \bus$weird ;
  initial `uvm_info("TB", "hello", UVM_LOW)
endmodule
class drv;
  task run();
    fork
      clk = 1;
    join_none
  endtask
endclass

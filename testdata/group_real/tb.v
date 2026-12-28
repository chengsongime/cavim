`timescale 1ns/1ps
module VENDOR_PLL (input clk); endmodule
module TB;
parameter W = 32;
reg clk = 0, seed = 0;
wire irq, irq2;
CHIP #(.BUS_W(W)) U_CHIP (.clk_i(clk), .seed_i(seed), .irq_o(irq), .irq2_o(irq2));
initial begin
    #1 if (irq !== 1'b0 || irq2 !== 1'b0) $display("FAIL idle %b %b", irq, irq2);
    seed = 1;
    // Every bit of address, data and strobe has to arrive.
    #1 if (irq === 1'b1 && irq2 === 1'b1) $display("GROUP_REAL_PASS %0d", W);
       else $display("FAIL %b %b", irq, irq2);
end
endmodule

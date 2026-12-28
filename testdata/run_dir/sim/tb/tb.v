`timescale 1ns/1ps
module tb;
reg        a;
wire [7:0] y;
top u_top (.i_a(a), .o_y(y));
initial begin
    a = 1;
    #1 $display("RUN_DIR y=%h", y);
    $finish;
end
endmodule

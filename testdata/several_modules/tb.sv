module tb;
logic clk = 0, rst_n = 0, go = 0, done = 0;
CHIP dut (.clk(clk), .rst_n(rst_n), .go(go), .done(done), .busy());
always #1 clk = ~clk;
initial begin
    $fsdbDumpfile("lanes.fsdb");
    $fsdbDumpvars(0, tb, "+struct", "+packedmda");
    #3 rst_n = 1; go = 1;
    #6 done = 1;
    #6 $finish;
end
endmodule

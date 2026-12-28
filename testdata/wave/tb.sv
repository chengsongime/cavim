module tb;
    bit clk;
    TOP dut(.clk(clk));
    initial begin
        $fsdbDumpfile("signals.fsdb");
        $fsdbDumpvars(0, tb.dut.U_A);
        $fsdbDumpvars(0, tb.dut.U_B.flag);
        $fsdbDumpvars(0, tb.dut.lanes[2].U_LEAF);
        repeat (8) #5 clk = ~clk;
        $finish;
    end
endmodule

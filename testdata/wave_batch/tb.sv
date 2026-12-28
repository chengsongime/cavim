module tb;
    bit clk;
    TOP dut(.clk(clk));
    initial begin
        $fsdbDumpfile("signals.fsdb");
        $fsdbDumpvars(0, tb.dut.U_A.wr_valid, tb.dut.U_A.wr_data, tb.dut.U_A.wr_ready);
        $fsdbDumpvars(0, tb.dut.U_A.fire, tb.dut.U_B.fire);
        repeat (8) #5 clk = ~clk;
        $finish;
    end
endmodule

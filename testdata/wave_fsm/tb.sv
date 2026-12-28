module tb;
    bit wr_clk, wr_rst_n, wr_valid, wr_ready, wr_debug;
    bit rd_clk, rd_reset, rd_req, rd_done;
    DUAL dut(.*);
    always #5 wr_clk = ~wr_clk;
    always #3 rd_clk = ~rd_clk;
    initial begin
        $fsdbDumpfile("signals.fsdb");
        $fsdbDumpvars(0, tb.dut);
        rd_reset = 1;
        #12 wr_rst_n = 1; rd_reset = 0;
        #10 wr_valid = 1; rd_req = 1;
        #10 wr_ready = 1; rd_done = 1;
        #20 $finish;
    end
endmodule

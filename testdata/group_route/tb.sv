module TB;
    reg enable;
    wire monitor, accepted;
    TOP DUT(.enable(enable), .monitor(monitor), .accepted(accepted));
    initial begin
        enable = 0;
        #1;
        if (monitor !== 0 || accepted !== 0 || DUT.U_DMA.U_DST.in_data !== 0) $fatal(1, "idle");
        enable = 1;
        #1;
        if (monitor !== 1 || accepted !== 1 || DUT.U_DMA.U_DST.in_data !== 12'habc) $fatal(1, "transfer");
        force DUT.U_DMA.U_DST.in_ready = 0;
        #1;
        if (monitor !== 1 || accepted !== 0 || DUT.U_ISP.U_SRC.out_ready !== 0) $fatal(1, "backpressure");
        $display("C5_ROUTE_PASS");
        $finish;
    end
endmodule

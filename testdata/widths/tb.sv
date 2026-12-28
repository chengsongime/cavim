module tb;
    top dut();
    initial begin
        dut.bus = 64'h0000_0080_0000_0100;
        #1;
        if ($bits(dut.bridge) == 32 && dut.bridge === 32'h8000_0001 &&
            dut.u64.i_data === 64'hffff_ffff_8000_0001)
            $display("SIM signed bridge OK");
        $finish;
    end
endmodule

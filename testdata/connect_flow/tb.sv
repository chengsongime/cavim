// Not in design.f: drives top for the simulation check of test_connect_flow.
module tb;
    logic i_clk = 1'b0;
    logic i_valid;
    wire  o_busy, o_tx;
    top dut (.i_clk(i_clk), .i_valid(i_valid), .o_busy(o_busy), .o_tx(o_tx));
    initial begin
        i_valid = 1'b0;
        #1 $display("SIM o_busy=%0d o_tx=%0d", o_busy, o_tx);
        i_valid = 1'b1;
        #1 $display("SIM o_busy=%0d o_tx=%0d", o_busy, o_tx);
        $finish;
    end
endmodule

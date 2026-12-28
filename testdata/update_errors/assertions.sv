// In the filelist, and never instantiated.
module assertions (input wire clk);
    always @(posedge clk) if (assertion_error) $fatal;
endmodule

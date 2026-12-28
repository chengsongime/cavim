module tb;
logic            clk = 0;
logic            rst_n = 0;
types_pkg::bus_t bus = '0;
CHIP dut (.clk(clk), .rst_n(rst_n), .bus(bus), .busy());
always #1 clk = ~clk;
initial begin
    if ($test$plusargs("plain")) begin
        $fsdbDumpfile("plain.fsdb");
        $fsdbDumpvars(0, tb);
    end
    else begin
        $fsdbDumpfile("shapes.fsdb");
        $fsdbDumpvars(0, tb, "+all");
    end
    #3 rst_n = 1; bus.lane[0].valid = 1;
    #9 $finish;
end
endmodule

module fifo_wrap (
    input logic clk,
    //input logic scan_en,
    input logic rst_n,
    output logic [7:0] dout
);

logic [7:0] data;
//logic  old_valid;
logic valid;

always_comb begin
    // The data goes out while valid is high.
    dout = '0;
        //dout = data;
    if (valid)
        dout = data;
end

fifo U_FIFO (
    .clk(clk),
    //.scan_en(scan_en),
    .rst_n(rst_n),
    .valid_out(valid),
    .dout(data)
);
endmodule

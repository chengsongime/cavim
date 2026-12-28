module TOP;
logic valid;
LANE U_LANE0 (.valid(valid));
LANE U_LANE1 (.valid(valid));
for (genvar i = 0; i < 3; i++) begin : bank
    logic [7:0] data;
    logic accept;
    FIFO #(
        .TAG(i)
    ) U_FIFO (
        .wr_data(data),
        .wr_valid(valid),
        .wr_ready(accept),
        .dbg()
    );
end
endmodule

module LANE (input logic valid);
logic [7:0] data;
logic accept;
FIFO U_A (
    .wr_data(data),
    .wr_valid(valid),
    .wr_ready(accept),
    .dbg()
);
FIFO #(.WIDTH(8)) U_B (.wr_data(data), .wr_valid(valid), .wr_ready(accept), .dbg());
endmodule

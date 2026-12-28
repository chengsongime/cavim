module TOP;
logic [7:0] payload;
logic valid;
logic ready;
FIFO U_DEFAULT (
    .wr_data(payload),
    .wr_valid(valid),
    .wr_ready(ready),
    .dbg()
);
for (genvar i = 1; i < 32; i++) begin : bank
    logic [i+7:0] data;
    logic accept;
    FIFO #(
        .WIDTH(i+8),
        .TAG(i)
    ) U_FIFO (
        .wr_data(data),
        .wr_valid(valid),
        .wr_ready(accept),
        .dbg()
    );
end
if (0) begin : unused
    FIFO U_DEAD ();
end
endmodule

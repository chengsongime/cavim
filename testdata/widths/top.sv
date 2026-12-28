module top;
    localparam int UNIT = 8;
    logic [63:0] bus;
    logic signed [7:0] small_q;
    logic [47:0] data48;
    fifo u8 (.i_data(bus[7:0]), .o_data(small_q));
    fifo #(.W(4 * UNIT)) u32 (
        .i_data(bus[39:8]),
        .o_data()
    );
    fifo #(48) u48 (.i_data(bus[47:0]), .o_data(data48));
    sink u64 (.i_data());
    sink u_check (.i_data(data48));
    fifo #(.W(UNKNOWN_W)) u_unknown (.i_data(), .o_data());
    fifo #(.W(32)) u_auto (.i_data(bus[31:0]), .o_data(w_auto));
endmodule

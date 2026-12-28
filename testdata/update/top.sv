module TOP;
    wire [11:0] payload = 12'habc;
    wire isp_ready;
    wire isp_valid = 1'b1;
    wire old;
    UNIT #(.W(12), .REMOVED(3)) U_A (
        .in_data({payload[11:8], payload[7:0]}), // 手写拼接
        .in_valid(isp_valid),
        .old_port(old), /* retain me */
        .in_ready(isp_ready),
        .dbg()
    );
    UNIT #(.OBSOLETE(4)) U_B (.gone(old), .in_data(payload[7:0]), .dbg());
    SHARED U_0();
    SHARED U_1();
endmodule

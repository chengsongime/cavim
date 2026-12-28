module sink (
    input logic clk,
    input logic i_hold  // 暂停
);
    logic hold_q;
    always_ff @(posedge clk) hold_q <= i_hold;
endmodule

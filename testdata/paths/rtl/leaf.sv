// 叶子模块
module leaf (
    input  logic       clk,
    input  logic       rst_n,
    input  logic [7:0] i_d,
    output logic [7:0] o_q,
    output logic       o_busy
);
    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) o_q <= '0;
        else o_q <= i_d;
    end
    assign o_busy = |o_q;
endmodule

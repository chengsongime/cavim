// A Verilog-2001 module: AutoFF writes into always_ff only.
module m_cnt (
    input            clk,
    input            rst_n,
    output     [3:0] y
);
    reg [3:0] cnt;
    reg [3:0] nxt_cnt;

    always @(*) begin
        nxt_cnt = cnt + 4'd1;
    end

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
        end else begin
        end
    end

    assign y = cnt;
endmodule

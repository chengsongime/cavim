module OTHER(input logic clk, input logic rst_n);
logic cnt, nxt_cnt;
always_ff @(posedge clk) begin
    if (!rst_n) begin
    end else begin
    end
end
endmodule

module STATES(input logic clk, input logic rst_n);
typedef enum logic [1:0] {BOOT, IDLE, SEND} state_t;
state_t cur_st;
state_t nxt_st;
state_t wr_cur_st, wr_hold;
state_t wr_nxt_st;
logic [7:0] nxt_cnt;
logic [7:0] cnt;
logic saved_en, enable;
logic [2:0] size;
logic [3:0] nxt_size;
always_ff @(posedge clk or negedge rst_n) begin
    if (!rst_n) begin
        cnt <= #DLY 8'h25;
    end else begin
        saved_en <= #DLY enable;
    end
end
endmodule

module CLOCKS(input logic clk, input logic aux_clk, input logic rst_n);
logic [1:0] cur_st, nxt_st;
always_ff @(posedge clk) begin
    if (!rst_n) begin
    end else begin
    end
end
always_ff @(posedge aux_clk) begin
    if (!rst_n) begin
    end else begin
    end
end
endmodule

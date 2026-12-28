module DUAL (
    input logic wr_clk, wr_rst_n, wr_valid, wr_ready, wr_debug,
    input logic rd_clk, rd_reset, rd_req, rd_done
);
    typedef enum logic [1:0] {IDLE, BUSY} state_t;
    state_t wr_cur_st, wr_nxt_st;
    logic [1:0] read_q, read_d;
    logic debug_led;
    logic [2:0] count, count_d;

    always_ff @(posedge wr_clk or negedge wr_rst_n)
        if (!wr_rst_n) wr_cur_st <= IDLE;
        else wr_cur_st <= wr_nxt_st;

    always @(posedge rd_clk) begin
        if (rd_reset) read_q <= 0;
        else read_q <= read_d;
        count <= count_d;
    end

    // Both controllers and unrelated logic deliberately share this block.
    always_comb begin
        count_d = count + 1'b1;
        debug_led = 0;
        wr_nxt_st = wr_cur_st;
        case (wr_cur_st)
            IDLE: begin
                if (wr_valid) wr_nxt_st = BUSY;
                if (wr_debug) debug_led = 1;
            end
            BUSY: if (wr_ready) wr_nxt_st = IDLE;
            default: wr_nxt_st = IDLE;
        endcase
        read_d = read_q;
        case (read_q)
            0: if (rd_req) read_d = 1;
            1: read_d = rd_done ? 0 : 1;
            default: read_d = 0;
        endcase
    end
endmodule

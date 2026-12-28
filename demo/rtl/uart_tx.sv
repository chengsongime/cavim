module UART_TX #(
    parameter int DIV_WIDTH = 16
)(
    input  logic                 clk,
    input  logic                 rst_n,

    input  logic [DIV_WIDTH-1:0] cfg_div,

    input  logic                 in_valid,
    output logic                 in_ready,
    input  logic [7:0]           in_data,

    output logic                 tx
);
parameter DLY = 0.1;

typedef enum logic [1:0] {
    IDLE,
    START,
    DATA,
    STOP
} state_t;

state_t cur_st ;
state_t nxt_st ;

logic [DIV_WIDTH-1:0] baud_div ;
logic [DIV_WIDTH-1:0] baud_cnt ;
logic                 baud_end ;
logic [2:0]           bit_idx  ;
logic [7:0]           payload  ;

assign in_ready = (cur_st == IDLE);
assign baud_end = (baud_cnt == baud_div);

always_comb begin
    nxt_st = cur_st;
    case (cur_st)
        IDLE:  if (in_valid) nxt_st = START;
        START: if (baud_end) nxt_st = DATA;
        DATA:  if (baud_end && bit_idx == 3'd7) nxt_st = STOP;
        STOP:  if (baud_end) nxt_st = IDLE;
        default: nxt_st = IDLE;
    endcase
end

// Latch the divider per frame. Each bit lasts cfg_div + 1 clocks.
always_ff @(posedge clk or negedge rst_n) begin
    if (!rst_n) begin
        cur_st <= #DLY IDLE;
        baud_div <= #DLY '0;
        baud_cnt <= #DLY '0;
        bit_idx <= #DLY '0;
        payload <= #DLY '0;
    end
    else begin
        cur_st <= #DLY nxt_st;
        if (in_ready) begin
            if (in_valid) begin
                payload <= #DLY in_data;
                baud_div <= #DLY cfg_div;
            end
        end
        else if (baud_end) begin
            baud_cnt <= #DLY '0;
            if (cur_st == DATA) begin
                bit_idx <= #DLY bit_idx + 1'b1;
            end
        end
        else begin
            baud_cnt <= #DLY baud_cnt + 1'b1;
        end
    end
end

assign tx = (cur_st == START) ? 1'b0 : (cur_st == DATA) ? payload[bit_idx] : 1'b1;

endmodule

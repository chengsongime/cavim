// Several modules in one file, the top first.
module CHIP (
    input  logic       clk,
    input  logic       rst_n,
    input  logic       go,
    input  logic       done,
    output logic [1:0] busy
);
for (genvar i = 0; i < 2; i++) begin : gen_lane
    LANE U_LANE (.clk(clk), .rst_n(rst_n), .go(go), .done(done), .busy(busy[i]));
end
endmodule

module automatic LANE (
    input  logic clk,
    input  logic rst_n,
    input  logic go,
    input  logic done,
    output logic busy
);
localparam IDLE = 2'd0;
localparam RUN  = 2'd1;
localparam WAIT = 2'd2;
logic [1:0] st;
logic [3:0] cnt;
logic       wr_en;
always @(posedge clk or negedge rst_n)
    if (!rst_n) begin
        st  <= IDLE;
        cnt <= 4'd0;
    end
    else begin
        cnt <= cnt + 4'd1;
        case (st)
            IDLE:    if (go) st <= RUN;
            RUN:     if (done) st <= WAIT;
            default: st <= IDLE;
        endcase
    end
assign wr_en = (st == RUN);
assign busy  = (st != IDLE);
for (genvar j = 0; j < 2; j++) begin : gen_buf
    logic wr_hit;
    assign wr_hit = wr_en & cnt[j];
end
CELL U_CELL (.a(wr_en));
endmodule

module CELL (input logic a);
logic seen;
assign seen = a;
endmodule

module UNUSED (input logic a);
endmodule

// Formatter stress sample: the constructs that make or break a formatter.
// Intentionally messy input; format it and review the result.
`ifndef FORMAT_STRESS_SV
`define FORMAT_STRESS_SV
`define MAX(a,b) ((a) > (b) ? (a) : (b))

package stress_pkg;
localparam int unsigned NUM_LANES=8,LANE_W=32, TAG_W = 6;
localparam int unsigned BUS_W = NUM_LANES*LANE_W;
typedef enum logic [2:0] {ST_IDLE=3'd0,ST_REQ=3'd1, ST_WAIT = 3'd2,ST_RSP=3'd3,ST_ERR=3'd7} state_t;
typedef struct packed {
logic valid;
logic [TAG_W-1:0] tag;
logic [NUM_LANES-1:0][LANE_W-1:0] data;
state_t state; // current state
} req_t;
typedef union packed { logic [BUS_W-1:0] flat; logic [NUM_LANES-1:0][LANE_W-1:0] lanes; } bus_u;
localparam req_t REQ_RESET = '{valid: 1'b0, tag: '0, data: '0, state: ST_IDLE};
localparam req_t REQ_DEFAULT = '{
  valid: 1'b1,
  tag: 6'h3f,
  data: '{default: 32'hdead_beef},
  state: ST_REQ
};
function automatic logic [TAG_W-1:0] next_tag(input logic [TAG_W-1:0] tag, input logic wrap, input logic [TAG_W-1:0] max_tag);
return (wrap && tag==max_tag) ? '0 : tag+1'b1;
endfunction
endpackage

interface stream_if #(parameter int W = 32) (input logic clk, input logic rst_n);
logic valid; logic ready; logic [W-1:0] data; logic last;
modport src (output valid, output data, output last, input ready);
modport dst (input valid,input data,input last, output ready);
modport mon (input valid, input ready, input data, input last);
endinterface

module FORMAT_STRESS import stress_pkg::*; #(
parameter int unsigned DATA_WIDTH=64, parameter int unsigned ADDR_WIDTH = 32,
parameter int unsigned NUM_MASTERS = 4, parameter int unsigned NUM_SLAVES=8,
parameter int unsigned FIFO_DEPTH = 16, parameter bit USE_ECC = 1'b1, parameter logic [ADDR_WIDTH-1:0] BASE_ADDR = 32'h4000_0000,
parameter type cfg_t = logic [15:0]
)(
input logic clk, input logic rst_n,
input logic [NUM_MASTERS-1:0][ADDR_WIDTH-1:0] m_addr,
input logic [NUM_MASTERS-1:0][DATA_WIDTH+(USE_ECC ? $clog2(DATA_WIDTH)+2 : 0)-1:0] m_wdata,
input req_t [NUM_MASTERS-1:0] m_req,
output logic [$clog2(NUM_SLAVES)-1:0] sel_idx,
output bus_u bus,
stream_if.src out_s,
stream_if.dst in_s
);
parameter DLY = 0.1;
localparam int unsigned ECC_W = USE_ECC ? $clog2(DATA_WIDTH)+2 : 0;
localparam int unsigned SEL_W = $clog2(NUM_SLAVES);
logic [NUM_MASTERS-1:0] grant, grant_d1, req_valid;
logic [DATA_WIDTH+ECC_W-1:0] wdata_sel;
logic [$clog2(NUM_MASTERS)-1:0] gnt_idx;
logic [ADDR_WIDTH-1:0] addr_sel, addr_offset;
state_t cur_st, nxt_st;
logic [7:0] mem [FIFO_DEPTH]; // unpacked array
cfg_t cfg;

// long ternary chain
assign sel_idx = (addr_offset < 32'h0000_1000) ? SEL_W'(0) : (addr_offset < 32'h0000_2000) ? SEL_W'(1) : (addr_offset < 32'h0001_0000) ? SEL_W'(2) : (addr_offset < 32'h0010_0000) ? SEL_W'(3) : SEL_W'(NUM_SLAVES-1);
assign addr_offset = addr_sel - BASE_ADDR;
assign wdata_sel = m_wdata[gnt_idx];
assign {out_s.valid, out_s.last} = {in_s.valid && grant_d1[gnt_idx], in_s.last};
assign out_s.data = {{(32-DATA_WIDTH%32){1'b0}}, wdata_sel[DATA_WIDTH-1:0]};
assign in_s.ready = out_s.ready&&(cur_st==ST_WAIT||cur_st==ST_RSP);

always_comb begin
nxt_st = cur_st;
unique case (cur_st)
ST_IDLE: if (|grant) nxt_st = ST_REQ;
ST_REQ: begin if (out_s.ready) nxt_st = ST_WAIT; end
ST_WAIT, ST_RSP: nxt_st = in_s.valid ? ST_RSP : ST_IDLE;
default: nxt_st = ST_ERR;
endcase
end

always_ff @(posedge clk or negedge rst_n) begin
if (!rst_n) begin cur_st <= #DLY ST_IDLE; grant_d1 <= #DLY '0; end
else begin cur_st <= #DLY nxt_st; grant_d1 <= #DLY grant; end
end

generate
for (genvar i = 0; i < NUM_MASTERS; i++) begin : g_master
logic hit;
assign req_valid[i] = m_req[i].valid;
assign hit = m_req[i].valid && (m_addr[i][ADDR_WIDTH-1:12] == BASE_ADDR[ADDR_WIDTH-1:12]);
if (USE_ECC) begin : g_ecc
ecc_enc #(.DATA_W(DATA_WIDTH), .ECC_W(ECC_W)) U_ENC (.clk(clk), .rst_n(rst_n), .data_i(m_wdata[i][DATA_WIDTH-1:0]), .ecc_o());
end else begin : g_no_ecc
end
end
endgenerate

rr_arbiter #(
.NUM_REQ(NUM_MASTERS), .LOCK_IN(1'b1), .FAIR(1'b1), .EXT_PRIO(1'b0), .DATA_T(logic [DATA_WIDTH-1:0]), .AXI_VLD_RDY(1'b1)
) U_ARBITER (
.clk_i(clk), .rst_ni(rst_n), .flush_i(1'b0), .rr_i('0), .req_i(req_valid), .gnt_o(grant), .data_i(m_wdata), .gnt_i(out_s.ready), .req_o(), .data_o(), .idx_o(gnt_idx)
);

`ifdef ASSERT_ON
initial begin $display("format_stress: %0d masters, %0d slaves", NUM_MASTERS, NUM_SLAVES); end
assert property (@(posedge clk) disable iff (!rst_n) $onehot0(grant)) else $error("grant not one-hot: %b", grant);
`endif
endmodule
`endif

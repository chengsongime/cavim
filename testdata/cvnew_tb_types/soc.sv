module SOC (
    input  logic          clk_i,
    input  logic          rst_ni,
    input  soc_pkg::req_t req_i,
    output soc_pkg::rsp_t rsp_o,
    output logic [3:0]    irq_o
);
import soc_pkg::*;
typedef struct packed {
    logic a;
    logic b;
} pair_t;
pair_t       pair;
pair_t       pair_cut;
logic [11:0] word;

PERIPH #(
    .CFG   (SOC_CFG),
    .req_t (req_t  ),
    .rsp_t (rsp_t  ),
    .NUM   (4      )
) U_PERIPH (
    .clk_i     (clk_i),
    .rst_ni    (rst_ni),
    .req_i     (req_i),
    .rsp_o     (rsp_o),
    .sub_rsp_i ('0),
    .irq_o     (irq_o)
);

CUT #(
    .T (pair_t)
) U_CUT (
    .d_i (pair),
    .d_o (pair_cut)
);

FIFO #(
    .WIDTH  (12         ),
    .data_t (logic[11:0])
) U_FIFO (
    .clk_i  (clk_i),
    .rst_ni (rst_ni),
    .data_i ({10'd0, pair_cut}),
    .data_o (word)
);

assign pair = word[1:0];
endmodule

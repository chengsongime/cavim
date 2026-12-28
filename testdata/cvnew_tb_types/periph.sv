module PERIPH #(
    parameter cfg_pkg::cfg_t CFG   = cfg_pkg::DEFAULT_CFG,
    parameter type           req_t = logic,
    parameter type           rsp_t = logic,
    parameter int            NUM   = 2
) (
    input  logic             clk_i,
    input  logic             rst_ni,
    input  req_t             req_i,
    output rsp_t             rsp_o,
    input  rsp_t [NUM-1:0]   sub_rsp_i,
    output logic [NUM-1:0]   irq_o
);
assign rsp_o = sub_rsp_i[0];
assign irq_o = {NUM{req_i.valid & CFG.addr_width[0]}};
endmodule

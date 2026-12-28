module LINK_RX import C2C_PKG::*; (
    clk, req_flitv, req_flit, req_ready, state_cur, state_credit, dbg_own, dbg_valid,
    link_up, link_err_cnt, irq
);
    typedef struct packed {logic a; logic b;} own_t;
    input  logic             clk;
    output logic             req_flitv;
    output req_flit_t        req_flit;
    input  logic             req_ready;
    output link_state_t      state_cur;
    input  credit_t          state_credit;
    output own_t             dbg_own;
    output logic             dbg_valid;
    output logic             link_up;
    output logic [7:0]       link_err_cnt;
    output logic             irq;

    assign req_flitv = req_ready;
    assign req_flit = '0;
    assign state_cur = RUN;
    assign dbg_own = '0;
    assign dbg_valid = clk;
    assign link_up = 1'b1;
    assign link_err_cnt = {4'd0, state_credit};
    assign irq = 1'b0;
endmodule

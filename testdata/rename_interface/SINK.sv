`include "def.vh"
module SINK (input logic clk, BUS_IF.slave port_if, output logic [3:0] q);
    typedef port_if.data_t word_t;
    word_t w;
    `UNUSED_VAR (port_if.req_valid)
    `DROP (port_if.req_valid)
    assign port_if.req_ready = port_if.req_valid;
    assign w = port_if.data;
    `STAGE(u_pipe, q, w);
endmodule

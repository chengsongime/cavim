`include "defs.vh"
module declared (
    input wire clk
);
    bus_if tmp_if [2] ();
    `NET (foo);
    for (genvar i = 0; i < 2; ++i) begin : g
        kid u_kid (.clk (clk), .a ('0), .cnt (), .upn (), .rdy (tmp_if[i].r));
    end
    kid u_foo (.clk (clk), .a ('0), .cnt (), .upn (), .rdy (foo_rdy));
endmodule

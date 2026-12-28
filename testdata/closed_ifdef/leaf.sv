module LEAF (
    input  wire clk,
    output wire dbg_flag,
    output wire dbg_busy
);
    assign dbg_flag = clk;
    assign dbg_busy = clk;
endmodule

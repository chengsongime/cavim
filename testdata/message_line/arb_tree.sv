module arb_tree #(
    parameter int unsigned NumIn = 64,
    parameter int unsigned DataWidth = 32,
    parameter type DataType = logic [DataWidth-1:0],
    parameter bit LockIn = 1'b0,
    parameter int unsigned IdxWidth = (NumIn > 1) ? $clog2(NumIn) : 1,
    parameter type idx_t = logic [IdxWidth-1:0]
) (
    input  logic                clk_i,
    input  DataType [NumIn-1:0] data_i,
    output DataType             data_o,
    output idx_t                idx_o
);
    assign data_o = data_i[0];
    assign idx_o = LockIn ? '0 : idx_t'(clk_i);
endmodule

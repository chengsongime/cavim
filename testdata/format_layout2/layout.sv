`define VX_XLEN 32
`define UP(x) (((x) != 0) ? (x) : 1)
module layout2 #(
    parameter A        = 1,      // first
    parameter LONGNAME = 22222,  // second
    parameter C        = 4,      // third
    parameter B        = 3       // fourth, with a comment too long for the column that the ones above stand in
) (
    input  wire        clk,        // clock
    input  wire [31:0] operand_a,  // first
    input  wire [31:0] operand_b,  // second
    output wire [31:0] out         // result
);
    logic [3:0] wr_ptr,      // write pointer
                rd_ptr,      // read pointer
                level;       // fill level
    wire        is_rem_op,
                is_word_op;
    wire [31:0] quotient, remainder;
    assign out = is_rem_op ? (is_word_op ? `VX_XLEN'($signed(remainder[31:0])) : remainder) :
                                 (is_word_op ? `VX_XLEN'($signed(quotient[31:0])) : quotient);
    wire [31:0] depth_sum = 32'($signed(operand_a) + $signed(operand_b) + $signed(quotient) + $signed(remainder));
    child #(
        .A        (1),    // first
        .LONGNAME (22222) // second
    ) u_child (
        .clk    (clk),       // clock
        .data   ({operand_a[31:2], // head
                  wr_ptr[1:0]}),   // tail
        .q      (quotient)
    );
    wire [2:0] short_one;
    wire is_first_request  = (operand_a[31:0] == operand_b[31:0]) && (quotient == remainder) && clk;
    wire is_first_response = (operand_b[31:0] == operand_a[31:0]) && (remainder == quotient) && clk;
endmodule
module child #(parameter A = 1, parameter LONGNAME = 2) (input wire clk, input wire [31:0] data, output wire [31:0] q);
    assign q = data;
endmodule

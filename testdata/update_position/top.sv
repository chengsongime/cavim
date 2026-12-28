module TOP (
    input  logic       clk,
    input  logic [7:0] a,
    output logic [7:0] x,
    output logic [7:0] y,
    output logic [7:0] z
);
    FIFO u_named (
        .clk (clk),
        .din (a),
        .dout(x)
    );
    SIDE u_side0 (.clk(clk), .a(x), .b(y), .c());
    SIDE u_side1 (.clk(clk), .a(y), .b(), .c(z));
endmodule

module ASPARE (
    input  logic       clk,
    input  logic [7:0] din,
    output logic [7:0] dout
);
FIFO U_FIFO (.clk(clk), .rst(1'b0), .push(1'b1), .din(din), .dout(dout));
endmodule

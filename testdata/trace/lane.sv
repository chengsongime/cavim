module lane (
    input logic [7:0] a, b,
    input logic sel,
    output logic [7:0] result
);
    logic [7:0] mux;
    assign mux = sel ? a : b;
    assign result = {mux[3:0], mux[7:4]};
endmodule

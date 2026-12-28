module FIFO #(
    parameter int  WIDTH  = 8,
    parameter type data_t = logic [WIDTH-1:0]
) (
    input  logic  clk_i,
    input  logic  rst_ni,
    input  data_t data_i,
    output data_t data_o
);
always_ff @(posedge clk_i or negedge rst_ni) begin
    if (!rst_ni) begin
        data_o <= '0;
    end
    else begin
        data_o <= data_i;
    end
end
endmodule

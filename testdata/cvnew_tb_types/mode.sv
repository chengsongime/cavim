module MODE import cfg_pkg::*; #(
    parameter mode_e          RESET = SLOW,
    parameter cfg_pkg::mode_e FIRST = cfg_pkg::FAST,
    parameter int             W     = 4
) (
    input  logic           clk_i,
    input  logic           rst_ni,
    input  logic [W-1:0]   a_i,
    output cfg_pkg::mode_e mode_o
);
always_ff @(posedge clk_i or negedge rst_ni) begin
    if (!rst_ni) begin
        mode_o <= RESET;
    end
    else if (a_i[0]) begin
        mode_o <= FIRST;
    end
end
endmodule

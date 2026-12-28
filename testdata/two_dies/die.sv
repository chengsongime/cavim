module leaf #(parameter int W = 8) (
    input logic         clk,
    input logic [W-1:0] din
);
endmodule
module die #(parameter int ID = 0) (
    input logic        clk,
    input logic [15:0] bus
);
    leaf #(.W(8)) u_same (.clk(clk), .din(bus[7:0]));
    leaf #(.W(8 + ID)) u_other (.clk(clk), .din(bus[7:0]));
endmodule
module board (
    input logic        clk,
    input logic [15:0] bus
);
    for (genvar d = 0; d < 2; d = d + 1) begin : g_die
        die #(.ID(d)) u_die (.clk(clk), .bus(bus));
    end
endmodule

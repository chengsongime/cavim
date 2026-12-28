module m_dly (
    input  logic       i_clk,
    input  logic       i_rst_n,
    input  logic [7:0] i_data
);
// Local parameters and types
// ------------------------------
localparam W = 8;

logic [7:0] r_count, w_count;

assign w_count = r_count + 8'd1;

always_ff @(posedge i_clk or negedge i_rst_n) begin
    if (!i_rst_n) begin
    end else begin
    end
end
endmodule

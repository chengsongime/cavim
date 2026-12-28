module m_top (
    input  logic       i_clk,
    input  logic       i_rst_n,
    input  logic [7:0] i_data
);
logic [7:0] r_count, w_count;
logic       w_valid, r_valid;
logic       r_flag, w_flag;

assign w_count = r_count + 8'd1;
assign w_valid = i_data[0];
assign w_flag  = i_data[1];

always_ff @(posedge i_clk or negedge i_rst_n) begin
    if (!i_rst_n) begin
        r_flag <= '0;
    end else begin
        r_flag <= w_flag;
    end
end
endmodule

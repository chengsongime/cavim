module m_broken (  
    input  [7:0] i_a,
    output [7:0] o_y
);
    always @(*) begin
        if (i_a[0])
    wire [7:0] w_0;
    assign w_0 = i_a + 8'd0;
    wire [7:0] w_1;
    assign w_1 = i_a + 8'd1;
    wire [7:0] w_2;
    assign w_2 = i_a + 8'd2;
    wire [7:0] w_3;
    assign w_3 = i_a + 8'd3;
    wire [7:0] w_4;
    assign w_4 = i_a + 8'd4;
    wire [7:0] w_5;
    assign w_5 = i_a + 8'd5;
    wire [7:0] w_6;
    assign w_6 = i_a + 8'd6;
    wire [7:0] w_7;
    assign w_7 = i_a + 8'd7;
    wire [7:0] w_8;
    assign w_8 = i_a + 8'd8;
    wire [7:0] w_9;
    assign w_9 = i_a + 8'd9;
    wire [7:0] w_10;
    assign w_10 = i_a + 8'd10;
    wire [7:0] w_11;
    assign w_11 = i_a + 8'd11;
    assign o_y = w_0 ^ w_11;
endmodule

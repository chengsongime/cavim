module a_style (  
    input            i_clk,  
    input      [7:0] i_a,
    output reg [3:0] o_y
);
    always @(posedge i_clk) o_y <= i_a;
    wire [3:0] w_cut = 9'd300;
endmodule

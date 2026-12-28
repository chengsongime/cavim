module src (input logic clk, output logic [7:0] o_data, output logic o_busy);
    assign o_data = 8'd0;
    assign o_busy = clk;
endmodule

module dst (input logic clk, input logic [7:0] i_data);
endmodule

module stat (input logic clk, input logic i_busy);
endmodule

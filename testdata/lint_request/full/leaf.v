module leaf (
    input  [7:0]        i_a,
    output [`WIDTH-1:0] o_y
);
    wire [3:0] w_cut = 9'd300;
    assign o_y = w_cut ^ undeclared;
endmodule

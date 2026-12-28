module c (
    input  logic [1:0] s_i,
    output logic       q_o
);
    always_comb begin
        q_o = 1'b0;
        case (s_i)
            2'd1: q_o = 1'b1;
        endcase
    end
endmodule

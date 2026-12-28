module src (output logic [3:0] o_code, output logic o_irq);
    assign o_code = '0;
    assign o_irq = 1'b0;
endmodule

module dst (input logic [3:0] i_code, input logic i_irq);
endmodule

module pair;
    src u_src ();
    dst u_dst ();
endmodule

module only_a (output logic o_irq);
    assign o_irq = 1'b1;
endmodule

module only_b (input logic i_irq);
endmodule

module src (output logic o_irq);
    assign o_irq = 1'b0;
endmodule

module dst (input logic i_irq);
endmodule

module core;
    src u_src ();
    dst u_dst ();
endmodule

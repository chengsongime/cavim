module CHIP;
    FAB U_FAB();
endmodule

module FAB();
    FROM U_FROM();
    TO U_TO();
endmodule

module FROM();
    CORE U_CORE();
endmodule

module CORE;
    TX U_TX();
endmodule

module TO;
    wire old_ready;
    RX U_RX(.in_ready(old_ready));
    wire kept = old_ready;
endmodule

module TX(output wire out_valid, input wire out_ready);
    assign out_valid = 1'b1;
endmodule

module RX(input wire in_valid, output wire in_ready);
    assign in_ready = in_valid;
endmodule

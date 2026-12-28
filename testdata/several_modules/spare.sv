module SPARE (input logic a);
CELL U_CELL (.a(a));
ONLY_HERE U_ONLY (.a(a));
endmodule

module ONLY_HERE (input logic a);
endmodule

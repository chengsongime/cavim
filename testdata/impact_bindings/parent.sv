module PARENT;
logic [3:0] data;
logic en;
logic done;
LEAF #(4, 2) U_ORDERED(data, en, );
LEAF U_STAR(.*);
LEAF U_NAMED(.data(data), .en, .done());
endmodule

module SECOND;
logic [3:0] data;
LEAF U_MISSING(.data(data), .done());
endmodule

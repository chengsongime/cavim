module leaf_core (input logic clk, output logic q);
endmodule
module leaf_sized (input logic clk, output logic q);
endmodule
module leaf_off (input logic clk, output logic q);
endmodule
module leaf_mix (input logic clk, output logic q);
endmodule
module leaf_none (input logic clk, output logic q);
endmodule
module leaf_done (input logic clk, output logic q);
endmodule
module leaf_param #(parameter int unsigned W = 1, parameter int unsigned D = 1) (input logic clk, output logic q);
endmodule
module leaf_wild (input logic clk, output logic q);
endmodule

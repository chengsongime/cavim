/* module legacy (input logic x);
module older (input logic x);
*/
(* keep_hierarchy = "yes" *) module first (input logic x, output logic y);
  assign y = x;
endmodule

package consts;
  localparam int K = 3;
endpackage

module second (input logic x, output logic y); assign y = x; endmodule module third (input logic x, output logic y);
  assign y = ~x;
endmodule

module top import types_pkg::*; (
  input  logic [PC_W-1:0] pc,
  output logic [PC_W+1:0] full,
  output int              n
);
  assign full = to_full(pc, 2'b00);
  assign n    = levels();
endmodule

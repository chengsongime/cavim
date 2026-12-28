module fresh import pkg::*; (
  input logic clk_i
);

endmodule

module body import pkg::*; #(
  parameter int N = 2
) (
  input logic clk_i // the only one
);

  logic a, b;

  // the first one
  sync i_first (
    .clk_i,
    .serial_i ( a ),
    .serial_o ( b )
  );
  for (genvar i = 0; i < N; i++) begin : gen_bits // each

  end
  for (genvar i = 0; i < N; i++) begin
      logic c;
      assign c = a;
  end
endmodule

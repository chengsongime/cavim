module OTHER import env_pkg::*; (output logic [WIDTH-1:0] q);
  logic other;
  assign other = 1'b1;
  assign q = {WIDTH{other}};
endmodule

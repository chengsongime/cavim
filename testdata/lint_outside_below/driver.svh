module driver(output logic a);
  logic [1:0] n;
  assign n[0] = 1'b0;
  assign n = 2'b1;
  if (1) begin : g_drive
    assign a = nowhere;
  end
endmodule

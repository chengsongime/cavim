interface bus_if (input logic clk);
  logic       req;
  logic [7:0] dat;
  modport src (output req, output dat);
  modport snk (input req, input dat);
endinterface

module sender (input logic go, input logic [7:0] d, bus_if.src m);
  assign m.req = go;
  assign m.dat = d;
endmodule

module receiver (bus_if.snk s, output logic [7:0] q);
  assign q = s.req ? s.dat : 8'h0;
endmodule

`ifndef BODY_SVH
`define BODY_SVH
// No parameter: B
localparam D = 4;
function automatic int body_f(input int F);
  return F + D;
endfunction
`ifdef DFT
parameter G = 2;
`endif
`endif

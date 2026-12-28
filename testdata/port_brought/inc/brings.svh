`define BRINGS_PRM(n) parameter n = 4;
`ifdef USE_LOC
  parameter J = 4;
`else
  parameter G = 4;
`endif
`ifdef DFT
  `BRINGS_PRM(D)
`endif
`ifdef DFT
  parameter M = F * 2;
  `define BRINGS_F `BRINGS_PRM(F)
`endif
  covergroup cg_t with function sample (logic a);
  endgroup
`ifdef DFT
  parameter H = 4; // not F
`endif

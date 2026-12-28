// So many conditions that nobody reads them.
`define PM input z,
`ifdef B0
`ifdef C0
`define PM input t0,
`endif
`endif
`ifdef B1
`ifdef C1
`define PM input t1,
`endif
`endif
`ifdef B2
`ifdef C2
`define PM input t2,
`endif
`endif
`ifdef B3
`ifdef C3
`define PM input t3,
`endif
`endif
`ifdef B4
`ifdef C4
`define PM input t4,
`endif
`endif
`ifdef B5
`ifdef C5
`define PM input t5,
`endif
`endif
`ifdef B6
`ifdef C6
`define PM input t6,
`endif
`endif
`ifdef B7
`ifdef C7
`define PM input t7,
`endif
`endif
`ifdef B8
`ifdef C8
`define PM input t8,
`endif
`endif
`ifdef B9
`ifdef C9
`define PM input t9,
`endif
`endif

module k_many (
  input a,
  `PM
  output b
);
endmodule

`define REAL input z,
`ifdef FPGA
`ifdef XILINX
`define REAL input r0,
`endif
`endif
`ifdef SIM
`ifdef TRACE
`define REAL input r1,
`endif
`endif
`ifdef DFT
`ifdef MBIST
`define REAL input r2,
`endif
`endif
`ifdef UPF
`ifdef RET
`define REAL input r3,
`endif
`endif

module k_real (
  input a,
  `REAL
  output b
);
endmodule

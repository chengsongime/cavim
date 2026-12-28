interface wb_if import gpu_pkg::*; #(
  parameter W = 1
) ();
  typedef struct packed {
    logic [W-1:0] tag;
    wb_t          info;
  } data_t;

  logic  valid;
  data_t data;

  modport master (output valid, output data);
  modport slave  (input  valid, input  data);
endinterface

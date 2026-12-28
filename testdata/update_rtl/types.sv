`define TAG_W 3
package types;
  typedef struct packed {
    logic go;
    logic flush;
    logic [7:0] d;
  } req_t;
endpackage

// Types a child port uses: a 66-bit struct and a 2-bit struct.
package bus_pkg;
  typedef struct packed {
    logic [63:0] data;
    logic [1:0]  err;
  } rsp_t;
  typedef struct packed {
    logic p;
    logic n;
  } tx_t;
endpackage

package bus_pkg;
  typedef enum logic [1:0] {IDLE, BUSY} state_t;
  typedef logic [3:0] tag;
  typedef struct packed {logic [3:0] tag; logic last;} beat_t;
  function automatic logic [3:0] next(logic [3:0] a);
    return a + 1;
  endfunction
endpackage

  localparam int LANES = 2;
  localparam int WIDTH = 8;
  typedef logic [WIDTH-1:0] word_t;
  logic busy;
  function automatic logic flip(input logic a);
    return ~a;
  endfunction

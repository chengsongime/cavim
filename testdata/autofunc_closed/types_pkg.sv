package types_pkg;
  parameter int PC_W = 30;
  function automatic logic [PC_W+1:0] to_full(input logic [PC_W-1:0] pc, input logic [1:0] low);
    return {pc, low};
  endfunction
  function automatic int levels();
    return 3;
  endfunction
endpackage

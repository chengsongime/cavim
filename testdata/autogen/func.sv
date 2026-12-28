module func_top (input logic [7:0] x, y, output logic [7:0] o, p);
  function automatic logic [7:0] add(input logic [7:0] aa, input logic [7:0] bb);
    return aa + bb;
  endfunction
  assign o = add({x[3:0], y[3:0]}, y) + 8'd1;
  assign p = add(x, /* gain */ y);
endmodule

module prod import pk::*; #(parameter W = 4, L = 2) (
  input  logic                clk,
  input  logic [7:0]          fb,
  output logic [7:0]          dat,
  output logic [W-1:0]        vec,
  output logic [L-1:0][W-1:0] two,
  output logic [7:0]          arr [3],
  output item_t               item
);
endmodule
module cons import pk::*; #(parameter W = 4, L = 2) (
  input  logic                clk,
  input  logic [7:0]          dat,
  input  logic [7:0]          alt,
  input  logic [W-1:0]        vec,
  input  logic [L-1:0][W-1:0] two,
  input  logic [7:0]          arr [3],
  input  item_t               item,
  input  logic [3:0]          slim,
  output logic                q
);
endmodule

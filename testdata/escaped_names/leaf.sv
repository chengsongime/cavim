// Names that are legal only with a backslash in front and a blank behind.
module scan_cell #(
    parameter \W-1 = 3
) (
    input  logic                 clk_i,
    input  logic                 \scan[0] ,
    input  logic [\W-1 :0]       \d.in ,
    output logic [\W-1 :0]       \q[0] ,
    output logic                 \reg 
);
endmodule

module \cell-a (
    input  logic       \clk[0] ,
    input  logic       \rst_n[0] ,
    input  logic       \clk[1] ,
    input  logic [3:0] \a[0] ,
    output logic [3:0] \y[0] 
);
endmodule

module sink (
    input logic       clk_i,
    input logic [3:0] \bus_d[0] ,
    input logic [3:0] bus_v
);
endmodule

module source (
    input  logic       clk_i,
    output logic [3:0] \bus_d[0] ,
    output logic [3:0] bus_v
);
endmodule

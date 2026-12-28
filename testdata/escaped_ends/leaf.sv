// Escaped names at the end of a list: what comes behind one needs a blank first.
module tap (
    input  logic clk,
    input  logic \reg ,
    input  logic \d.in ,
    input  logic late
);
endmodule

module cond (
    input logic clk,
    input logic \a.b ,
    input logic p
`ifdef DFT
    , input logic \se[0]
`endif
);
endmodule

module \m.od (
    input logic clk,
    input logic late
);
endmodule

module src (
    input  logic       clk,
    output logic [3:0] bus_v,
    output logic       \reg 
);
endmodule

module snk (
    input logic       clk,
    input logic [3:0] bus_v,
    input logic       \reg 
);
endmodule

module mid_a (
    input  logic clk,
    output logic \o[0]
);
    src u_s (.clk(clk), .\reg (\o[0] ));
endmodule

module mid_b (input logic clk, input logic \i[0] );
    snk u_k (
        .clk  (clk),
        .\reg (\i[0] )
    );
endmodule

module both #(
    parameter \A-1 = 3,
    parameter A_1 = 4
) (
    input  logic            clk,
    input  logic            rst_n,
    input  logic [\A-1 :0]  \A.1 ,
    output logic [A_1-1:0]  \A+1 
);
endmodule

module tail (
    input logic clk,
    input logic \reg ,
    input logic p
`ifdef DFT
    , input logic \se[0]
`endif
);
endmodule

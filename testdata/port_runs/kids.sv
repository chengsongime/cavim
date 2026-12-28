module behind (
  input  logic clk_i,
  input  logic [3:0] a0,  // a port
  input  logic [3:0] a1,  // a port
  input  logic [3:0] a2,  // a port
  input  logic [3:0] a3,  // a port
  input  logic [3:0] a4,  // a port
  input  logic [3:0] a5,  // a port
  input  logic [3:0] a6,  // a port
  input  logic [3:0] a7,  // a port
  input  logic [3:0] a8,  // a port
`ifdef DFT
  input  logic [3:0] s0,  // a port
  input  logic [3:0] s1,  // a port
  input  logic [3:0] s2,  // a port
  input  logic [3:0] s3,  // a port
  input  logic [3:0] s4,  // a port
  input  logic [3:0] s5,  // a port
`endif
  input  logic [3:0] b0,  // a port
  input  logic [3:0] b1,  // a port
  input  logic [3:0] b2,  // a port
  input  logic [3:0] b3,  // a port
  input  logic [3:0] b4,  // a port
  input  logic [3:0] b5,  // a port
  input  logic [3:0] b6,  // a port
  input  logic [3:0] b7,  // a port
  input  logic [3:0] b8,  // a port
  input  logic [3:0] b9,  // a port
  input  logic [3:0] b10,  // a port
  input  logic [3:0] b11,  // a port
  input  logic [3:0] b12,  // a port
  input  logic [3:0] b13,  // a port
  input  logic [3:0] b14,  // a port
  input  logic [3:0] b15,  // a port
  input  logic [3:0] b16,  // a port
  input  logic [3:0] b17,  // a port
  input  logic [3:0] b18,  // a port
  input  logic [3:0] b19,  // a port
  input  logic [3:0] b20,  // a port
  input  logic [3:0] b21,  // a port
  input  logic [3:0] b22,  // a port
  input  logic [3:0] b23,  // a port
  input  logic [3:0] b24,  // a port
  input  logic [3:0] b25,  // a port
  input  logic [3:0] b26,  // a port
  input  logic [3:0] b27,  // a port
  input  logic [3:0] b28,  // a port
  input  logic [3:0] b29,  // a port
  input  logic [3:0] b30,  // a port
  input  logic [3:0] b31,  // a port
  input  logic [3:0] b32,  // a port
  input  logic [3:0] b33,  // a port
  input  logic [3:0] b34,  // a port
  input  logic [3:0] b35,  // a port
  input  logic [3:0] b36,  // a port
  input  logic [3:0] b37,  // a port
  input  logic [3:0] b38,  // a port
  input  logic [3:0] b39,  // a port
  // synopsys translate_off
  input  logic [3:0] t0,  // a port
  input  logic [3:0] t1,  // a port
  input  logic [3:0] t2,  // a port
  input  logic [3:0] t3,  // a port
  input  logic [3:0] t4,  // a port
  // synopsys translate_on
  input  logic [3:0] c0,  // a port
  input  logic [3:0] c1,  // a port
  input  logic [3:0] c2,  // a port
  input  logic [3:0] c3,  // a port
  input  logic [3:0] c4,  // a port
  input  logic [3:0] c5,  // a port
  input  logic [3:0] c6,  // a port
`ifdef DFT
  input  logic [1:0] last_a [2]
`else
  output logic last_b
`endif
);
endmodule

module front (
   clk_i  //|< i
  ,a0  //|< i
  ,a1  //|< i
  ,a2  //|< i
  ,a3  //|< i
  ,a4  //|< i
  ,a5  //|< i
  ,a6  //|< i
  ,a7  //|< i
  ,a8  //|< i
`ifdef DFT
  ,s0  //|< i
  ,s1  //|< i
  ,s2  //|< i
  ,s3  //|< i
  ,s4  //|< i
  ,s5  //|< i
`endif
  ,b0  //|< i
  ,b1  //|< i
  ,b2  //|< i
  ,b3  //|< i
  ,b4  //|< i
  ,b5  //|< i
  ,b6  //|< i
  ,b7  //|< i
  ,b8  //|< i
  ,b9  //|< i
  ,b10  //|< i
  ,b11  //|< i
  ,b12  //|< i
  ,b13  //|< i
  ,b14  //|< i
  ,b15  //|< i
  ,b16  //|< i
  ,b17  //|< i
  ,b18  //|< i
  ,b19  //|< i
  ,b20  //|< i
  ,b21  //|< i
  ,b22  //|< i
  ,b23  //|< i
  ,b24  //|< i
  ,b25  //|< i
  ,b26  //|< i
  ,b27  //|< i
  ,b28  //|< i
  ,b29  //|< i
  ,b30  //|< i
  ,b31  //|< i
  ,b32  //|< i
  ,b33  //|< i
  ,b34  //|< i
  ,b35  //|< i
  ,b36  //|< i
  ,b37  //|< i
  ,b38  //|< i
  ,b39  //|< i
);
input clk_i;
input a0;
input a1;
input a2;
input a3;
input a4;
input a5;
input a6;
input a7;
input a8;
input b0;
input b1;
input b2;
input b3;
input b4;
input b5;
input b6;
input b7;
input b8;
input b9;
input b10;
input b11;
input b12;
input b13;
input b14;
input b15;
input b16;
input b17;
input b18;
input b19;
input b20;
input b21;
input b22;
input b23;
input b24;
input b25;
input b26;
input b27;
input b28;
input b29;
input b30;
input b31;
input b32;
input b33;
input b34;
input b35;
input b36;
input b37;
input b38;
input b39;
`ifdef DFT
input s0;
input s1;
input s2;
input s3;
input s4;
input s5;
`endif
endmodule

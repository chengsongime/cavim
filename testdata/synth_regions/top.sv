`define OVF .ov_o ()

module cnt (
  input  logic       clk_i,
  output logic       ov_o,
  output logic       dbg_o
);
  assign ov_o = clk_i, dbg_o = clk_i;
endmodule

module src (
  input  logic       clk_i,
  output logic       m_valid_o,
  output logic [7:0] m_data_o,
  output logic       dbg_o
);
  assign m_valid_o = clk_i, m_data_o = {8{clk_i}}, dbg_o = clk_i;
endmodule

module dst (
  input logic       clk_i,
  input logic       s_valid_i,
  input logic [7:0] s_data_i
);
endmodule

// A region right above an instance, and at the end of its connections.
module par (
  input  logic clk_i,
  output logic ov_o
);
  logic dbg;
  // synopsys translate_off
  initial $display("par");
  // synopsys translate_on
  cnt u_cnt (
    .clk_i (clk_i),
    .ov_o  (ov_o),
    .dbg_o (dbg)
  );

  // the second one
  cnt u_end (
    .clk_i (clk_i)
    // synopsys translate_off
    , .dbg_o (dbg)
    // synopsys translate_on
  );

  // synthesis translate_off
  initial $display("closed");
  // synthesis translate_on

  // the third one
  cnt u_mid (
    .clk_i (clk_i),
    /* pragma translate_off */
    .dbg_o (dbg),
    /* pragma translate_on */
    .ov_o  ()
  );
  cnt u_mac (
    .clk_i (clk_i),
    // synopsys translate_off
    .dbg_o (dbg),
    // synopsys translate_on
    `OVF
  );
endmodule

module gpar (
  input logic clk_i
); // synopsys translate_off
  initial $display("gpar");
  // synopsys translate_on
  src u_src (
    .clk_i (clk_i)
    // synopsys translate_off
    , .dbg_o (dbg)
    // synopsys translate_on
  );
  dst u_dst (
    .clk_i (clk_i)
  );
endmodule

module epar (
  input  logic clk_i
  // synopsys translate_off
  , output logic dbg_o
  // synopsys translate_on
);
  src u_exp (
    .clk_i (clk_i)
    // synopsys translate_off
    , .dbg_o (dbg_o)
    // synopsys translate_on
  );
endmodule

// Its last port gets another name.
module leg (
  input  logic clk_i,
  output logic dbg_o,
  output logic last_o
);
  assign dbg_o = clk_i, last_o = clk_i;
endmodule

module lpar (
  input  logic clk_i,
  output logic ov_o
);
  logic dbg;
  leg u_leg (
    .clk_i (clk_i),
    // synopsys translate_off
    .dbg_o (dbg),
    // synopsys translate_on
    .last_o (ov_o)
  );
endmodule

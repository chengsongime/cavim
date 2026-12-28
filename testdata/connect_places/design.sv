// `soc` is below a testbench and below the chip: one place of the text, two
// instances.  `pad` really stands at two places.
module timer (
  input  logic clk_i,
  output logic expired_o
);
  assign expired_o = clk_i;
endmodule

module gpio_core (
  input  logic clk_i,
  output logic irq_o
);
  assign irq_o = clk_i;
endmodule

module gpio (
  input  logic clk_i,
  output logic irq_o
);
  gpio_core i_core (
    .clk_i,
    .irq_o ( irq_o )
  );
endmodule

module pad (
  input  logic clk_i,
  output logic pad_o
);
  pad_core i_core (.clk_i, .pad_o);
endmodule

module pad_core (
  input  logic clk_i,
  output logic pad_o
);
  assign pad_o = clk_i;
endmodule

module soc (
  input logic clk_i
);
  logic timer_irq;

  timer i_timer (
    .clk_i     ( clk_i     ),
    .expired_o ( timer_irq )
  );

  gpio i_gpio (
    .clk_i ( clk_i ),
    .irq_o ()
  );

  pad i_pad_a (
    .clk_i,
    .pad_o ()
  );
  pad i_pad_b (
    .clk_i,
    .pad_o ()
  );
endmodule

module tb;
  logic clk;
  soc i_soc (.clk_i(clk));
endmodule

module chip (
  input logic clk_i
);
  soc i_soc (.clk_i);
endmodule

module domain (
  input  logic clk_i,
  output logic [3:0] exp_o
);
  logic [3:0] exp;
  logic       ovf;
  assign exp_o = exp;

  // the first timer
  // counts the clock
  timer i_timer (
    .clk_i      ( clk_i  ),
    .en_i       ( 1'b1   ),
    .overflow_o (        ),
    .expired_o  ( exp[0] )
  );

  /* another one,
     with a condition */
  timer i_timer_b (
    .clk_i      ( clk_i  ),
`ifdef GATED
    .en_i       ( clk_i  ),
`else
    .en_i       ( 1'b1   ),
`endif
    .expired_o  ( exp[1] )
  );

  assign ovf = 1'b0; // not about the timer below
  timer u_one ( .clk_i( clk_i ), .overflow_o(), .en_i( 1'b1 ), .expired_o( exp[2] ) );

  timer u_last (
    .clk_i      ( clk_i  ),
    .en_i       ( 1'b1   ),
    .expired_o  ( exp[3] ),
    .overflow_o (        )
  );

  timer u_note (
    .clk_i      ( clk_i  ),
    .en_i       ( 1'b1   ),
    .overflow_o (        ), // left open: never overflows
    .expired_o  (        )
  );

  timer u_net (
    .clk_i      ( clk_i  ),
    .en_i       ( 1'b1   ),
    .overflow_o ( ovf    ),
    .expired_o  (        )
  );

  for (genvar i = 0; i < 4; i++) begin : gen_cells
    cell_b i_cell (
      .clk_i ( clk_i ),
      .q_o   (       )
    );
  end
endmodule

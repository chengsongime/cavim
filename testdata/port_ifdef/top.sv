// The connections of ports that errcnt.sv has under `ifdef ERRCNT.
module top (
  input  logic       clk_i,
  output logic [7:0] a_o,
  output logic [7:0] b_o,
  output logic [2:0] alarm
);
  // Written without it: AutoInst would put any_err_o beside alarm_o.
  errcnt u_plain (
    .clk_i   (clk_i),
    .cnt_o   (a_o),
    .sum_o   (),
    .alarm_o (alarm[0])
  );

  // sum_o goes behind alarm_o, which stays.
  errcnt u_last (
    .clk_i   (clk_i),
    .cnt_o   (b_o),
    .alarm_o (alarm[1])
  );

  // gone_i is in no branch of the module.
  errcnt u_gone (
    .clk_i   (clk_i),
    .gone_i  (clk_i),
    .alarm_o (alarm[2]),
    .sum_o   (),
    .cnt_o   ()
  );

  errcnt u_new (
    .clk_i (clk_i),
    .cnt_o ()
  );

`ifdef ERRCNT
  // With the same condition around it.
  errcnt u_same (
    .clk_i (clk_i),
    .sum_o (),
    .cnt_o ()
  );
`else
  // It never has this port.
  errcnt u_never (
    .clk_i   (clk_i),
    .alarm_o (alarm[2]),
    .sum_o   (),
    .cnt_o   ()
  );
`endif

  // All of them are there.
  errcnt u_has (
    .clk_i (clk_i),
`ifdef ERRCNT
    .any_err_o (),
    .alarm_o   (),
`endif
    .sum_o (),
    .cnt_o ()
  );

endmodule

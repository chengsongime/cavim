module UART
  import uart_reg_pkg::*;
#(
  parameter logic [NumAlerts-1:0] AlertAsyncOn = {NumAlerts{1'b1}},
  parameter bit                   EnableRacl   = 1'b0,
  parameter bit                   RaclErrorRsp = EnableRacl,
  parameter int                   Depth        = NumRegs * 2
) (
  input  logic                           clk_i,
  output bus_pkg::rsp_t                  tl_o,
  output bus_pkg::tx_t [NumAlerts-1:0]   alert_tx_o,
  output logic         [Depth-1:0]       fill_o,
  output int                             count_o
);
  assign tl_o       = '0;
  assign alert_tx_o = '0;
  assign fill_o     = '0;
  assign count_o    = 0;
endmodule

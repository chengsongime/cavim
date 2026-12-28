// =============================================================================
// File        : tb_core.sv
// Module      : tb_core
// Project     : TODO
// Author      : tester
// Created     : 2026-12-19
// -----------------------------------------------------------------------------
// Description :
//   TODO: what this testbench checks.
// -----------------------------------------------------------------------------
// Revision History :
//   Version  Date        Author      Description
//   1.0      2026-12-19  tester      Initial version
// =============================================================================

`timescale 1ns/1ps

module tb_core;

  // ===========================================================================
  // Parameters
  // ===========================================================================
  parameter CLK_PERIOD = 10; // ns
  parameter Width = 8;

  // ===========================================================================
  // Clock and reset generation
  // ===========================================================================
  logic  clk_i ;
  logic  rst_ni;

  initial begin
    clk_i = 1'b0;
    forever begin
      #(CLK_PERIOD / 2) clk_i = ~clk_i;
    end
  end

  // Reset released away from the active (rising) edge.
  initial begin
    rst_ni = 1'b0;
    repeat (5) begin
      @(posedge clk_i);
    end
    @(negedge clk_i) rst_ni = 1'b1;
  end

  // ===========================================================================
  // DUT signals
  // ===========================================================================
  logic [Width-1:0] data_i;
  logic [Width-1:0] data_o;

  // ===========================================================================
  // DUT instance
  // ===========================================================================
  core #(
    .Width (Width)
  ) i_dut (
    .clk_i  (clk_i ),
    .rst_ni (rst_ni),
    .data_i (data_i),
    .data_o (data_o)
  );

  // ===========================================================================
  // Stimulus
  // ===========================================================================
  initial begin
    data_i = '0;
    @(posedge rst_ni);
    // TODO: drive the DUT inputs
  end

  // ===========================================================================
  // Checkers
  // ===========================================================================

  // ===========================================================================
  // Waveform dump (FSDB)
  //   To write tb_core.fsdb compile with
  //   :vcs +define+FSDB_DUMP -debug_access+all -kdb
  // ===========================================================================
`ifdef FSDB_DUMP
  initial begin
    $fsdbDumpfile("tb_core.fsdb");
    $fsdbDumpvars(0, tb_core, "+struct", "+packedmda");
  end
`endif

  // ===========================================================================
  // Timeout and finish
  // ===========================================================================
  initial begin
    #1000000;
    $display("%t: TIMEOUT", $time);
    $finish;
  end

endmodule: tb_core

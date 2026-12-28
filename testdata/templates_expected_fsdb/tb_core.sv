// =============================================================================
// File        : tb_core.sv
// Module      : TB_CORE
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

module TB_CORE;

// =============================================================================
// Parameters
// =============================================================================
parameter CLK_PERIOD = 10; // ns
parameter DLY = 0.1;

// =============================================================================
// Clock and reset generation
// =============================================================================
logic  clk   ;
logic  rst_n ;

initial begin
    clk = 1'b0;
    forever begin
        #(CLK_PERIOD / 2) clk = ~clk;
    end
end

// Reset released away from the active (rising) edge.
initial begin
    rst_n = 1'b0;
    repeat (5) begin
        @(posedge clk);
    end
    @(negedge clk) rst_n = 1'b1;
end

// =============================================================================
// DUT signals
// =============================================================================
// TODO: one line per DUT port

// =============================================================================
// DUT instance
// =============================================================================
CORE U_DUT (
    .clk   (clk  ),
    .rst_n (rst_n)
);

// =============================================================================
// Stimulus
// =============================================================================
initial begin
    @(posedge rst_n);
    // TODO: drive the DUT inputs
end

// =============================================================================
// Checkers
// =============================================================================

// =============================================================================
// Waveform dump (FSDB)
//   To write TB_CORE.fsdb compile with
//   :vcs +define+FSDB_DUMP -debug_access+all -kdb
// =============================================================================
`ifdef FSDB_DUMP
initial begin
    $fsdbDumpfile("TB_CORE.fsdb");
    $fsdbDumpvars(0, TB_CORE, "+struct", "+packedmda");
end
`endif

// =============================================================================
// Timeout and finish
// =============================================================================
initial begin
    #1000000;
    $display("%t: TIMEOUT", $time);
    $finish;
end

endmodule: TB_CORE

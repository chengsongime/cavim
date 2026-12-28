// =============================================================================
// File        : ${TM_FILENAME}
// Module      : ${2:${CV_MODULE}}
// Project     : TODO
// Author      : ${CV_AUTHOR}
// Created     : ${CV_DATE}
// -----------------------------------------------------------------------------
// Description :
//   ${1:TODO: what this module does and where it sits in the design.}
// -----------------------------------------------------------------------------
// Revision History :
//   Version  Date        Author      Description
//   1.0      ${CV_DATE}  ${CV_AUTHOR_COL}Initial version
// =============================================================================

module $2 #(
    parameter DATA_WIDTH = 8
)(
    // ---- Clock and reset ----------------------------------------------------
    input  wire                  clk,
    input  wire                  rst_n,
    // ---- ${3:Input stream} -------------------------------------------------------
    input  wire                  in_valid,
    output wire                  in_ready,
    input  wire [DATA_WIDTH-1:0] in_data
);

// =============================================================================
// Local parameters
// =============================================================================
parameter DLY = 0.1; // register update delay (rule 4)

// =============================================================================
// ${4:TODO: functional block name}
//   TODO: what this block does
// =============================================================================
$0
// =============================================================================
// Output assignments
// =============================================================================

endmodule // $2

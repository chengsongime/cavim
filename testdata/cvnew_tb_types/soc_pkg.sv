package cfg_pkg;
typedef struct packed {
    logic [7:0] addr_width;
    logic [7:0] data_width;
} cfg_t;
localparam cfg_t DEFAULT_CFG = '{addr_width: 8'd32, data_width: 8'd32};
typedef enum logic [1:0] {OFF, SLOW, FAST} mode_e;
endpackage

package soc_pkg;
localparam cfg_pkg::cfg_t SOC_CFG = '{addr_width: 8'd16, data_width: 8'd32};
typedef struct packed {
    logic        valid;
    logic [15:0] addr;
} req_t;
typedef struct packed {
    logic        ready;
    logic [31:0] data;
} rsp_t;
endpackage

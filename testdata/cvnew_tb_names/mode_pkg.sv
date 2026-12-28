package mode_pkg;
typedef enum integer {MUL_NONE = 0, MUL_SLOW = 1, MUL_FAST = 2} mul_e;
typedef enum int {BIT_NONE, BIT_FULL} bit_e;
typedef enum {ROUND_UP, ROUND_DOWN} round_e;
typedef logic [31:0] addr_t;
localparam int WIDTH = 8;
localparam addr_t BASE = 32'h1000;
endpackage

package BUS_PKG;
    localparam int ID_WIDTH = 4;
    typedef enum logic [1:0] {IDLE, BUSY, DONE} state_t;
    typedef struct packed {
        logic [3:0] id;
        logic [7:0] data;
    } beat_t;
endpackage

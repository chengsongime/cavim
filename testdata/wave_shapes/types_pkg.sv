package types_pkg;
    typedef struct packed {
        logic       valid;
        logic [7:0] data;
    } req_t;
    typedef struct packed {
        req_t [1:0] lane;
        logic       err;
    } bus_t;
    typedef enum logic [1:0] {ST_IDLE, ST_RUN, ST_DONE} state_e;
endpackage

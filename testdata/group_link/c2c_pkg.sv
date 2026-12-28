package C2C_PKG;
    typedef struct packed {
        logic [6:0]  opcode;
        logic [47:0] addr;
    } req_flit_t;
    typedef enum logic [1:0] {STOP, ACT, RUN, DEACT} link_state_t;
    typedef logic [3:0] credit_t;
endpackage

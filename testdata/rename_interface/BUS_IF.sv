interface BUS_IF;
    typedef logic [3:0] data_t;
    logic  req_valid;
    logic  req_ready;
    data_t data;
    modport master (output req_valid, data, input req_ready);
    modport slave (input req_valid, data, output req_ready);
endinterface

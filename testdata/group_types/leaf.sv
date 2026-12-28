package pk;
    typedef struct packed { logic a; logic b; } pair_t;
endpackage

interface BUS;
    logic v;
    modport master (output v);
    modport slave (input v);
endinterface

module SRC #(parameter N = 2) (
    BUS.master              bus_if,
    output wire [N-1:0][7:0] vec_data,
    output wire             vec_valid,
    output pk::pair_t       vec_pair
);
    assign bus_if.v = 1'b1;
    assign vec_data = '0;
    assign vec_valid = 1'b1;
    assign vec_pair = '0;
endmodule

module DST #(parameter N = 2) (
    BUS.slave              bus_if,
    input wire [N-1:0][7:0] vec_data,
    input wire             vec_valid,
    input pk::pair_t       vec_pair
);
endmodule

module OTHER (input logic a, output logic y);
    typedef logic data_t;
    data_t r;
    assign r = a;
    assign y = r;
endmodule

module sink
    import types::*;
(
    input  flit_t d,
    output logic  q
);
    assign q = ^d;
endmodule

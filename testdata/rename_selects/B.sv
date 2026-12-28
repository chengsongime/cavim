// Its own type of that name with that field, and a signal called like it.
module B (
    input  logic d,
    output logic q
);
    typedef struct packed { logic v; logic mm; } in_t;
    in_t  x [2][2];
    logic mm;
    assign mm        = d;
    assign x[0][0]   = '0;
    assign x[0][1].v = 1'b0;
    assign x[1]      = '{default: '0};
    assign x[0][1].mm = mm;
    assign q = x[0][1].mm;
endmodule

module A import types_pkg::*; (
    input  logic            d,
    input  logic            i,
    input  in_t  [1:0][1:0] pin,
    output logic [6:0]      q
);
    logic           mm;
    in_t [1:0][2:0] p2;
    in_t [1:0]      mix [3];
    in_t            u3 [2][2][2];
    out_t           o1 [2];
    row_t           rows [2];
    assign mm = d;
    always_comb begin
        p2   = '0;
        mix  = '{default: '0};
        u3   = '{default: '0};
        o1   = '{default: '0};
        rows = '{default: '0};
        p2[0][1].mm = mm;
        mix[2][i + 1'b0].mm = d;
        u3[1][0][1].mm = d;
        o1[0].sub.mm = d;
        o1[1].ar[p2[0][1].mm].mm = d;
        rows[1] /* row */ [2]
            .mm = d;
    end
    assign q = {pin[i][1].mm, p2[0][1].mm, mix[2][0].mm, u3[1][0][1].mm,
                o1[0].sub.mm, o1[1].ar[1].mm, rows[1][2].mm};
endmodule

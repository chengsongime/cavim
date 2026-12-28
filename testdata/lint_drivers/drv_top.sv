module drv_top (
    input  logic       clk,
    input  logic       a,
    input  logic       b,
    output logic       two_ff,
    output logic       two_assign,
    output logic       fine
);
    function logic inv(input logic v);
        inv = ~v;
    endfunction
    logic other;
    always_ff @(posedge clk) two_ff <= inv(a);
    always_ff @(posedge clk) two_ff <= b;
    assign two_assign = a;
    assign two_assign = b;
    always_ff @(posedge clk) other <= inv(b);
    sink u_sink (.d('{last: other, beat: '0}), .q(fine));
endmodule

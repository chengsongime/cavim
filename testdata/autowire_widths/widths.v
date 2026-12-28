// AutoWire: widths of sums, and of nets whose driver does not tell.
module take (input [4:0] i, output en);
endmodule

module widths (
    input  [7:0]  a,
    input  [7:0]  b,
    input  [3:0]  f,
    output [15:0] y,
    output        z
);
    function [2:0] ones;
        input [3:0] v;
        ones = v[0] + v[1] + v[2] + v[3];
    endfunction

    assign y = {en[0], flags, cnt, 1'b0, sum};
    assign flags = f[0] + f[1] + f[2] + f[3];
    assign cnt = ones(f);
    assign sum = a + b;
    assign next = a + 1'b1;
    assign z = next == sum;
    assign cfg = u_take.i;
    take u_take (.i(cfg[4:0]), .en(en));
endmodule

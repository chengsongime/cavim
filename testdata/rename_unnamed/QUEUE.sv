module QUEUE (
    input  logic       clk,
    input  logic       d,
    output logic [2:0] q
);
    `define LANES 2
    struct packed {
        logic                           waiting;
        struct packed { logic waiting; } sub;
        logic [`LANES-1:0]              n;
    } pend[2], one;
    union packed {
        logic [1:0]                    bits;
        struct packed { logic hi, lo; } half;
    } view;
    logic waiting;

    assign waiting   = d & cfg_pkg::CFG.on;
    assign view.bits = 2'b10;
    always_ff @(posedge clk) begin
        pend[0].waiting <= waiting;
        pend[1]         <= '{waiting: d, sub: '{waiting: waiting}, n: '0};
        one.waiting     <= pend[0].waiting & pend[1].sub.waiting;
    end
    assign q = {one.waiting, view.half.hi, waiting};
endmodule

module top (
    input  logic clk_i,
    output logic irq_o,
    output logic beat_o
);
    timer i_timer (
        .clk_i     (clk_i),
        .expired_o (irq_o),
        .tick_o    (beat_o)
    );
endmodule

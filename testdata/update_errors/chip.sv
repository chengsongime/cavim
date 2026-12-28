module chip (input wire clk, input wire go, output wire done, output wire q);
    wire wild;
    unit u_named (
        .clk  (clk),
        .done (done)
    );
    star u_star (.clk, .done(wild));
    SRAM_VENDOR u_ram (.A (clk), .Q (q));
endmodule

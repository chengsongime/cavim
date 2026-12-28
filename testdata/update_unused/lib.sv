// Nobody instantiates these: one cannot be elaborated without a value for its
// parameter, the default of the other is no valid one.
module core #(parameter int unsigned N) (input logic clk);
    for (genvar i = 0; i < N; i++) begin : g_bit
        leaf_core u_core (
            .clk (clk),
            .q   ()
        );
    end
endmodule

module sized #(parameter int unsigned DW = 0) (input logic clk);
    localparam int unsigned Beats = util::ceil_div(64, DW);
    if (Beats > 1) begin : g_many
        leaf_sized u_many (
            .clk (clk),
            .q   ()
        );
    end else begin : g_one
        leaf_sized u_one (
            .clk (clk),
            .q   ()
        );
    end
endmodule

module wild #(parameter int unsigned N) (input logic clk);
    logic q;
    leaf_wild u_wild (.*);
endmodule

module mid #(
    parameter bit BIG = 0
) (
    bus_if in_if
);
    if (BIG) begin : g_big
        leaf u_wide (
            .i (8'd0)
        );
    end else begin : g_small
        leaf #(
            .W (4)
        ) u_leaf (
            .i (in_if.data)
        );
    end
endmodule

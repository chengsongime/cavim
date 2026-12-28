module chip (
    input logic clk_i
);

    source u_src (
        .clk_i (clk_i)
    );

    sink u_snk (
        .clk_i (clk_i)
    );

    scan_cell u_old (
        .clk_i    (clk_i),
        .\scan[0] (1'b0)
    );

    scan_cell u_line (.clk_i(clk_i), .\scan[0] (1'b0), .\gone[0] ());

    scan_cell \u_e[0] (.clk_i(clk_i));

endmodule

module fresh (
    input logic clk_i
);

endmodule

module tops (
    input logic clk
);
    logic \reg ;

    tap u_own (
        .clk (clk),
        .\reg
    );

    tap u_note (
        .clk (clk),
        .\reg   // the last one
    );

    tap u_line (.clk(clk), .\reg );

    tap u_gone (.clk(clk), .\d.in (), .late(), .\reg , .\gone ());

    cond u_cond (
        .clk (clk),
        .p   (1'b0)
`ifdef DFT
        , .\se[0] (1'b0)
`endif
    );

    \m.od u_mod (
        .clk (clk)
    );
endmodule

module chip (
    input logic clk
);
    logic \w[0] ;

    mid_a u_a (.clk(clk), .\o[0] (\w[0] ));
    mid_b u_b (.clk(clk), .\i[0] (\w[0] ));
endmodule

module pair (
    input logic clk
);
    logic       \reg ;
    logic [3:0] \n[0] ;

    src u_ps (
        .clk   (clk),
        .bus_v (\n[0] ),
        .\reg
    );

    snk u_pk (
        .clk   (clk),
        .bus_v (\n[0] ),
        .\reg
    );
endmodule

module top_tail (
    input logic clk
);
    logic \reg ;
    tail u_tail (
        .clk (clk),
        .\reg
`ifdef DFT
        , .\se[0] (1'b0)
`endif
    );
endmodule

module ends (
    input logic clk
);
    src u_es (
        .clk (clk)
    );

    snk u_ek (
        .clk (clk)
    );
endmodule

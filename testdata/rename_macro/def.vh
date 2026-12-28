`define STAGE(dst, src) \
    CELL #( \
        .W   (4) \
    ) r_``dst ( \
        .clk (clk), \
        .d   (src),   \
        .q   (dst) \
    )
`define ENABLED (en)
`define CONN(p) .p (p)
`define PAIR(p) .p (p), .ok (p)
`define MAYBE (en)

`define BUFFER(q, d) \
    UNIT u_buf_`__LINE__ ( \
        .clk_i (clk), \
        .d_i   (d), \
        .q_o   (q) \
    )

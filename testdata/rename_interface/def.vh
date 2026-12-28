`define UNUSED_VAR(x) always @(x) begin end
`define DROP(x)
`define STAGE(name, dst, src) \
    PIPE #(.W ($bits(dst))) name (.clk (clk), .d_in (src), .d_out (dst))

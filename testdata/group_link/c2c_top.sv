module C2C_TOP (
    input  logic clk
);
    LINK_RX U_LINK_RX (
        .clk          (clk),
        .req_flitv    (req_flitv),
        .req_flit     (),
        .req_ready    (req_ready),
        .link_up      (link_up),
        .link_err_cnt (link_err_cnt)
    );
endmodule

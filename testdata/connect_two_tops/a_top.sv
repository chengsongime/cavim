module a_top;
    only_a u_a ();
    src u_src ();
    dst u_dst0 ();
    dst u_dst1 ();
    for (genvar i = 0; i < 2; i++) begin : g_more
        src u_more ();
        pair u_pair ();
    end
endmodule

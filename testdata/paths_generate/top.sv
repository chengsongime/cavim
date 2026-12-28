module TOP;
    for (genvar c = 0; c < 4; ++c) begin : g_c
        if (c < 4) begin : g_on
            MID #(.W(c + 4)) u_mid ();
        end
    end
    // An error of the design: the instances under it are not known.
    if (NO_SUCH_NAME) begin : g_bad
        MID u_bad ();
    end
endmodule

module top;
    bus_if u_if ();
    mid #(
        .BIG (1)
    ) u_mid (
        .in_if (u_if)
    );
endmodule

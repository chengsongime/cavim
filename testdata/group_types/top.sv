module TOP;
    BUS link ();
    BUS other ();
    SRC U_SRC (.bus_if (link));
    DST U_DST (.bus_if (link));
    DST U_FAR (.bus_if (other));
    DST U_TWIN (.bus_if (link.slave));
endmodule

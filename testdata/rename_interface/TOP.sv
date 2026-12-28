module TOP (input logic clk, output logic [3:0] q, output logic y);
    BUS_IF bus_if ();
    assign bus_if.req_valid = clk;
    assign bus_if.data      = 4'h5;
    SINK u_sink (.clk(clk), .port_if(bus_if), .q(q));
    OTHER u_other (.a(bus_if.req_ready), .y(y));
endmodule

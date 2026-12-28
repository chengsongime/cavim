module top;
    bank #(.COUNT(17), .ENABLE(1)) u_plic ();
    bank #(.COUNT(3), .ENABLE(0)) u_disabled ();
    leaf u_lane [3:2] ();
endmodule

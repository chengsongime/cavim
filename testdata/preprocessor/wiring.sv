module source(output logic y);
    assign y = 1'b1;
endmodule
module wiring;
`ifdef FEATURE
    source u_on (.y(active_wire));
`else
    source u_off (.y(disabled_wire));
`endif
endmodule

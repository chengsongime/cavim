// Every way to write `.*`, for a unit that got `flush` and `state` and lost `scan`.
module lacks (input logic clk, output logic q);
    unit u_lacks (.*);
endmodule

module has (input logic clk, input logic flush, output logic q);
    logic [1:0] state;
    unit u_has (.*);
endmodule

module lines (input logic clk, output logic out);
    unit u_lines (
        .*,
        .q    (out),
        .scan (clk)  // the old chain
    );
    unit u_first (.q(), .*);
endmodule

// Nothing is known of what is below it.
module spare #(parameter int unsigned N) (input logic clk, output logic q);
    logic flush;
    unit u_spare (.*);
endmodule

module chip (input logic clk, output logic q);
    lacks u_a (.clk(clk), .q());
    lacks u_b (.clk(clk), .q(q));
    has   u_c (.clk(clk), .flush(clk), .q());
    lines u_d (.clk(clk), .out());
endmodule

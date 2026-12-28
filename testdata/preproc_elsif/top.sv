module kid (input wire clk, input wire [7:0] a, output wire [7:0] q);
endmodule

module top (input wire clk, input wire [7:0] a, output wire [7:0] q);

kid u_kid (
    .clk (clk)
);

reg [7:0] r;
always @(posedge clk) begin
    if (a[0]) begin
    `ifdef MODE_A
        r <= a;
    `elsif MODE_B
        r <= a + 8'd1;
    `else
        r <= a + 8'd2;
    `endif
    end
	`ifdef MODE_C
	r[0] <= a[1];
	`elsif MODE_A
	r[0] <= a[2];
	  `else
	r[0] <= a[3];
	`endif
end
`ifdef MODE_A wire one; `elsif MODE_B wire two; `else wire three; `endif

endmodule

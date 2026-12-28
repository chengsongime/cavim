module ram (input a, output reg b);
`ifdef  MONITOR
wire    m;
`endif//def MONITOR
`ifndef SYNTHESIS
wire y;
`endif  //SYNTHESIS
`ifdef ONE wire x; `endif
`ifndef TWO wire z;
`else   wire   w;  // two
`endif /* TWO */
always @(*) begin
`ifdef C   b=a;
`elsif D b  =  ~a;
`else   begin b = 1; end
`endif	// C
end
endmodule

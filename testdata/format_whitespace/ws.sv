module WS (
    input  logic       clk,   
	input  logic       rst_n,
    output logic [7:0] o_q
);
parameter DLY = 0.1;

logic [7:0] r_q;	
// note:	keep	tabs here
initial $display("a	b");
/* block	comment */

always_ff @(posedge clk or negedge rst_n) begin
	if (!rst_n) begin  
		r_q <= #DLY '0;
	end
	else begin
		r_q <= #DLY r_q + 1'b1;	
	end
end

assign o_q = r_q;   

endmodule

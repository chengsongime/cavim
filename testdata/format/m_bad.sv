module m_bad(input logic clk,input logic rst_n,output logic [7:0] o_data);
logic [7:0] a;
logic [7:0] bb;
always_ff @(posedge clk or negedge rst_n) begin
if(!rst_n) begin
a<='0;
bb<='0;
end else begin
a<=a+1;
bb<=bb+2;
end
end
assign o_data=a+bb;
endmodule

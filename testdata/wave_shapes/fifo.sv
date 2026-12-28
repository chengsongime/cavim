module FIFO #(parameter DEPTH = 2) (
    input  logic       clk,
    input  logic       rst,
    input  logic       push,
    input  logic [7:0] din,
    output logic [7:0] dout
);
if (DEPTH == 1) begin : gen_single
    logic [7:0] single;
    always_ff @(posedge clk) if (push) single <= din;
    assign dout = single;
end
else begin : gen_multi
    logic [DEPTH-1:0][7:0] storage;
    logic                  wptr;
    always_ff @(posedge clk) if (rst) wptr <= '0; else if (push) begin
        storage[wptr] <= din;
        wptr          <= ~wptr;
    end
    assign dout = storage[0];
end
endmodule

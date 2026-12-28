module CHIP (
    input  logic            clk,
    input  logic            rst_n,
    input  types_pkg::bus_t bus,
    output logic            busy
);
logic [1:0][7:0] dout;
for (genvar i = 0; i < 2; i++) begin : gen_lane
    logic hit;
    assign hit = bus.lane[i].valid;
    FIFO #(.DEPTH(2)) U_FIFO (.clk(clk), .rst(~rst_n), .push(hit), .din(bus.lane[i].data), .dout(dout[i]));
end
FIFO #(.DEPTH(1)) U_SINGLE (.clk(clk), .rst(~rst_n), .push(bus.err), .din(dout[0]), .dout());
logic [1:0] bits;
DFF U_BITS [1:0] (.clk(clk), .rst_n(rst_n), .d(bus.lane[0].data[1:0]), .q(bits));
CTRL U_CTRL (.clk(clk), .rst_n(rst_n), .bus(bus), .busy(busy));
endmodule

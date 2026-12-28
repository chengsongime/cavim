module FIFO #(
    parameter int DATA_WIDTH = 8,
    parameter int ADDR_WIDTH = 4
)(
    input  logic                  clk,
    input  logic                  rst_n,

    input  logic                  wr_valid,
    output logic                  wr_ready,
    input  logic [DATA_WIDTH-1:0] wr_data,

    output logic                  rd_valid,
    input  logic                  rd_ready,
    output logic [DATA_WIDTH-1:0] rd_data
);
parameter DLY = 0.1;

logic [DATA_WIDTH-1:0] mem [2**ADDR_WIDTH] ;
logic [ADDR_WIDTH:0]   wr_ptr              ;
logic [ADDR_WIDTH:0]   rd_ptr              ;
logic                  fifo_full           ;

always_ff @(posedge clk or negedge rst_n) begin
    if (!rst_n) begin
        wr_ptr <= #DLY '0;
        rd_ptr <= #DLY '0;
    end
    else begin
        if (wr_valid && wr_ready) begin
            mem[wr_ptr[ADDR_WIDTH-1:0]] <= #DLY wr_data;
            wr_ptr <= #DLY wr_ptr + 1'b1;
        end
        if (rd_valid && rd_ready) begin
            rd_ptr <= #DLY rd_ptr + 1'b1;
        end
    end
end

assign fifo_full = (wr_ptr[ADDR_WIDTH] != rd_ptr[ADDR_WIDTH])
    && (wr_ptr[ADDR_WIDTH-1:0] == rd_ptr[ADDR_WIDTH-1:0]);
assign wr_ready = !fifo_full;
assign rd_valid = (wr_ptr != rd_ptr);
assign rd_data = mem[rd_ptr[ADDR_WIDTH-1:0]];

endmodule

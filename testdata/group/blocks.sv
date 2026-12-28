module ISP #(parameter W = 8) (
    output logic out_valid,
    output logic [W-1:0] out_data,
    input logic out_ready,
    output logic out_last,
    input logic out_dbg,
    output logic outside_data,
    output logic bad_dir,
    output logic signed [7:0] bad_sign,
    output logic [7:0] bad_size,
    output logic bad_ok
);
    assign out_valid = 1;
    assign out_data = 42;
    assign out_last = out_ready;
endmodule

module DMA #(parameter W = 8) (
    input logic in_valid,
    input logic [W-1:0] in_data,
    output logic in_ready,
    input logic in_last,
    input logic in_keep,
    output logic wrong_dir,
    input logic [7:0] wrong_sign,
    input logic [3:0] wrong_size,
    input logic wrong_ok,
    output logic [31:0] axi_mst_awaddr,
    output logic axi_mst_awvalid,
    input logic axi_mst_awready,
    input logic [1:0] axi_mst_bresp,
    output logic axi_mst_bready
);
    assign in_ready = in_valid;
    assign axi_mst_awaddr = 32'h1234;
    assign axi_mst_awvalid = 1;
    assign axi_mst_bready = 1;
endmodule

module DDR (
    input logic [31:0] axi_slv_awaddr,
    input logic axi_slv_awvalid,
    output logic axi_slv_awready,
    output logic [1:0] axi_slv_bresp,
    input logic axi_slv_bready
);
    assign axi_slv_awready = axi_slv_awvalid;
    assign axi_slv_bresp = axi_slv_bready ? 2 : 0;
endmodule

module SOURCE(
    input logic clk,
    output logic out_valid, input logic out_ready, output logic [7:0] out_data,
    output logic bad_valid, input logic bad_ready, output logic [7:0] bad_data,
    output logic dup_valid, dup_VALID,
    output logic axis_mst_tvalid, input logic axis_mst_tready,
    output logic [15:0] axis_mst_tdata, output logic axis_mst_tkeep,
    output logic [15:0] apb_mst_paddr, output logic apb_mst_psel, apb_mst_penable, apb_mst_pwrite,
    output logic [31:0] apb_mst_pwdata, input logic [31:0] apb_mst_prdata, input logic apb_mst_pready,
    output logic [1:0] axi_mst0_awvalid, input logic axi_mst0_wvalid,
    output logic [1:0] axi_mst0_bresp, input logic axi_mst0_arready,
    input logic [31:0] axi_mst0_rdata, output logic signed [7:0] axi_mst0_awaddr,
    output bit axi_mst0_wlast
);
    assign out_valid = 1;
    assign out_data = 8'h53;
endmodule

module SINK(
    input logic clk,
    input logic in_valid, output logic in_ready, input logic [7:0] in_data,
    input logic bad_valid, output logic bad_ready, input logic [7:0] bad_data,
    input logic out_valid, output logic out_ready, input logic [7:0] out_data,
    input logic axis_slv_tvalid, output logic axis_slv_tready,
    input logic [15:0] axis_slv_tdata, input logic axis_slv_tkeep,
    input logic [15:0] apb_slv_paddr, input logic apb_slv_psel, apb_slv_penable, apb_slv_pwrite,
    input logic [31:0] apb_slv_pwdata, output logic [31:0] apb_slv_prdata, output logic apb_slv_pready,
    input logic [1:0] axi_slv_awvalid, output logic axi_slv_wvalid,
    input logic [1:0] axi_slv_bresp, input logic axi_slv_arready,
    output logic [15:0] axi_slv_rdata, input logic [7:0] axi_slv_awaddr,
    input bit axi_slv_wlast
);
    assign in_ready = in_valid;
endmodule

module LEFT(input logic c);
    SOURCE U_SRC(.clk(c));
endmodule
module RIGHT(input logic c);
    SINK U_DST(.clk(c));
endmodule

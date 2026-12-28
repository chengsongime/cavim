module SOURCE(
    input logic [3:0] cfg_mode,
    input logic cfg_en,
    output logic out_valid,
    input logic out_ready,
    output logic [7:0] out_data,
    output logic out_last,
    output logic unused
);
endmodule

module SINK(
    input logic in_valid,
    output logic in_ready,
    input logic [7:0] in_data,
    input logic in_last
);
endmodule

module LINKS(input logic [7:0] cfg);
SOURCE U_ISP (
    .cfg_mode({cfg[1:0], cfg[5:4]}),
    .cfg_en(1'b1),
    .out_valid(isp_valid),
    .out_ready(isp_ready),
    .out_data(isp_data),
    .unused()
);
SINK U_DMA (
    .in_valid(isp_valid),
    .in_ready(isp_ready),
    .in_data(isp_data),
    .in_last()
);
endmodule

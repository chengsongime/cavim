module SRC (
    output wire [11:0] out_data,
    output wire        out_valid,
    input  wire        out_ready
);
    assign out_data  = 12'd1;
    assign out_valid = out_ready;
endmodule

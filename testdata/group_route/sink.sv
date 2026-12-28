module SINK (
    input wire [11:0] in_data,
    input wire in_valid,
    output wire in_ready
);
    assign in_ready = in_valid && (in_data == 12'habc);
endmodule

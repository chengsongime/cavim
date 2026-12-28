module SOURCE #(parameter W = 8) (
    input wire enable,
    output wire [W-1:0] out_data,
    output wire out_valid,
    input wire out_ready,
    output wire accepted
);
    assign out_data = enable ? 12'habc : 0;
    assign out_valid = enable;
    assign accepted = out_ready && out_valid;
endmodule

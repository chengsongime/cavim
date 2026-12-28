module LEFT(input wire enable, output wire monitor, output wire accepted);
    wire [11:0] local_data;
    SOURCE #(.W(12)) U_SRC (
        .enable(enable),
        .out_data(local_data), // keep the internal consumer
        .out_valid(),
        .accepted(accepted)
    );
    assign monitor = local_data[11];
endmodule

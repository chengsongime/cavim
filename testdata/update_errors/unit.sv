module unit (
    input  wire clk,
    input  wire go,
    output wire done
);
    assign done = clk & go;
endmodule

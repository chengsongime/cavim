module TOP(input wire enable, output wire monitor, output wire accepted);
    LEFT U_ISP (.enable(enable), .monitor(monitor), .accepted(accepted));
    RIGHT U_DMA ();
endmodule

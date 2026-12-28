module bank #(parameter COUNT = 2, parameter ENABLE = 0) ();
    if (ENABLE) begin : enabled
        for (genvar i = 1; i < COUNT; i++) begin : source_gen
            leaf u_gateway (.o_irq());
        end
    end else begin : bypass
        leaf u_idle (.o_irq());
    end
endmodule

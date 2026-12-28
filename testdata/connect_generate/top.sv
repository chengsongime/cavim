module top;
    localparam bit UsePad = 1;
    src u_src ();
    dst u_dst ();
    for (genvar i = 0; i < 2; i++) begin : gen_buf
        buf_cell u_buf ();
    end
    // Never active, and its module is not in the design (as OpenTitan's
    // prim_pad_attr): the search must still count as complete.
    if (!UsePad) begin : gen_unused
        vendor_pad_attr u_attr ();
    end
endmodule

interface bus_if;
    logic       valid;
    logic [7:0] data;
    modport master (output valid, data);
    modport slave (input valid, data);
endinterface

module src (
    input logic        clk,
    output logic       o_err,
    output logic [7:0] raw_out,
    output logic       cfg_valid,
    output logic [3:0] cfg_data,
    bus_if.master      bus_out_if,
    bus_if.master      o
);
    assign o_err            = clk;
    assign raw_out          = 8'h00;
    assign cfg_valid        = clk;
    assign cfg_data         = 4'h0;
    assign bus_out_if.valid = clk;
    assign bus_out_if.data  = 8'h01;
    assign o.valid          = clk;
    assign o.data           = 8'h02;
endmodule

module dst (
    input logic       clk,
    input logic       i_err,
    input logic [7:0] raw_in,
    input logic       cfg_valid,
    input logic [3:0] cfg_data,
    bus_if.slave      bus_in_if,
    bus_if.slave      i
);
endmodule

module top (
    input logic clk
);
    bus_if      link ();
    bus_if      short_link ();
    logic       err;
    logic [7:0] raw;
    logic       cfg_valid;
    logic [3:0] cfg_data;

    src u_src (
        .clk        (clk),
        .o_err      (err),
        .raw_out    (raw),
        .cfg_valid  (cfg_valid),
        .cfg_data   (cfg_data),
        .bus_out_if (link),
        .o          (short_link)
    );
    dst u_dst (
        .clk       (clk),
        .i_err     (err),
        .raw_in    (raw),
        .cfg_valid (cfg_valid),
        .cfg_data  (cfg_data),
        .bus_in_if (link),
        .i         (short_link)
    );
endmodule

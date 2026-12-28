interface bus_if;
    typedef struct packed {
        logic [3:0] uuid;
        logic       eop;
        logic [7:0] data;
    } data_t;
    logic  valid;
    data_t data;
    modport master (output valid, data);
endinterface

module sender (
    input logic       clk,
    input logic [3:0] id,
    input logic [7:0] byte_in,
    bus_if.master     out_if
);
    bus_if hold_if ();
    always_ff @(posedge clk) hold_if.data <= {id, 1'b1, byte_in};
    assign out_if.valid     = 1'b1;
    assign out_if.data.uuid = hold_if.data.uuid;
    assign out_if.data.eop  = hold_if.data.eop;
    assign out_if.data.data = hold_if.data.data;
endmodule

module cluster (
    input  logic       clk,
    input  logic [3:0] id,
    input  logic [7:0] byte_in,
    output logic [3:0] id_out
);
    bus_if link_if ();
    sender u_sender (
        .clk     (clk),
        .id      (id),
        .byte_in (byte_in),
        .out_if  (link_if)
    );
    assign id_out = link_if.data.uuid;
endmodule

module top (
    input  logic       clk,
    input  logic [3:0] id,
    input  logic [7:0] byte_in,
    output logic [3:0] id_out
);
    cluster g_clusters_0_cluster_g_sockets_0_socket (
        .clk     (clk),
        .id      (id),
        .byte_in (byte_in),
        .id_out  (id_out)
    );
endmodule

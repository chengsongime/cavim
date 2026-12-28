`define N_LANE 4

interface m_bus_if;
    logic vld;
    modport master (output vld);
    modport slave (input vld);
endinterface

module m_src(
    output logic       o_flag,
    output logic [3:0] o_bus,
    output logic [7:0] o_low,
    output logic [7:0] o_far,
    output logic       o_busy,
    m_bus_if.master    lane_if [`N_LANE],
    m_bus_if.master    mon_if
);
    assign mon_if.vld = 1'b0;
    assign {o_flag, o_bus, o_low, o_far, o_busy} = '0;
    for (genvar g = 0; g < `N_LANE; g++) begin : gen_vld
        assign lane_if[g].vld = 1'b0;
    end
endmodule

module m_dst(
    input  logic       i_flag,
    input  logic [3:0] i_bus,
    input  logic [3:0] i_low,
    input  logic [7:0] i_far,
    m_bus_if.slave     one_if,
    m_bus_if.slave     mon_if,
    output logic       o_q
);
    assign o_q = |{i_flag, i_bus, i_low, i_far, one_if.vld, mon_if.vld};
endmodule

module m_top(
    output logic o_q
);
    wire [0:0] flag;
    wire [`N_LANE-1:0] bus;
    logic [15:0] big;
    logic [15:0] far;
    logic busy;
    m_bus_if lane_if [`N_LANE] ();
    m_bus_if mon_if ();
    m_src u_src (
        .o_flag  (flag),
        .o_bus   (bus),
        .o_low   (big[7:0]),
        .o_far   (far[7:0]),
        .o_busy  (busy),
        .lane_if (lane_if),
        .mon_if  (mon_if)
    );
    m_dst u_dst (
        .i_flag (flag[0]),
        .i_bus  (bus[3:0]),
        .i_low  (big[3:0]),
        .i_far  (far[15:8]),
        .one_if (lane_if[1]),
        .mon_if (mon_if),
        .o_q    (o_q)
    );
endmodule

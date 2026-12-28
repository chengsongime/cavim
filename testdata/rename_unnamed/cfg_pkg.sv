package cfg_pkg;
    localparam struct packed {
        logic       on;
        logic [3:0] depth;
    } CFG = '{on: 1'b1, depth: 4'd2};
endpackage

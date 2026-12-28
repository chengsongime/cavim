module CTRL (
    input  logic            clk,
    input  logic            rst_n,
    input  types_pkg::bus_t bus,
    output logic            busy
);
types_pkg::state_e state_d;
types_pkg::state_e state_q;
STATE_REG #(.T(types_pkg::state_e)) U_STATE (.clk(clk), .rst_n(rst_n), .state_i(state_d), .state_o(state_q));
always_comb begin
    state_d = state_q;
    case (state_q)
        types_pkg::ST_IDLE: if (bus.lane[0].valid) state_d = types_pkg::ST_RUN;
        types_pkg::ST_RUN:  if (bus.err) state_d = types_pkg::ST_DONE;
        default:            state_d = types_pkg::ST_IDLE;
    endcase
end
assign busy = (state_q != types_pkg::ST_IDLE) | bus.lane[1].data[3];
endmodule

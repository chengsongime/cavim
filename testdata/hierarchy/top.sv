module top (
  input  logic       clk, go,
  input  logic [7:0] d, a,
  output logic [7:0] q, r, s,
  output logic [3:0] n
);
  typedef struct packed { logic valid; logic [7:0] data; } req_t;
  req_t       req_q;
  logic [7:0] lanes [0:1];
  logic [7:0] ram_q;

  always_ff @(posedge clk) req_q.data <= d;
  assign req_q.valid = go;

  for (genvar i = 0; i < 2; i++) begin : g_lane
    logic [7:0] lane_d;
    assign lane_d = req_q.data;
    leaf #(.NAME("lane")) u_leaf (.clk, .a(lane_d), .y(lanes[i]));
  end
  leaf u_plain (.clk(clk), .a(lanes[0]), .y(r));

  bus_if   u_bus (.clk);
  sender   u_tx (.go(go), .d(lanes[1]), .m(u_bus));
  receiver u_rx (.s(u_bus), .q(q));

  assign ram_q = a;
  assign s = ram_q;

  first  u_first  (.x(go),   .y(n[0]));
  second u_second (.x(go),   .y(n[1]));
  third  u_third  (.x(n[1]), .y(n[2]));
  assign n[3] = 1'b0;
endmodule

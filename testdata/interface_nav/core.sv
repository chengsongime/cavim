module core (
  output logic       o_eop,
  output logic [7:0] o_uuid
);
  wb_if #(.W(4)) lane_if [`NAV_LANES] ();
  wb_if #(.W(4)) sum_if ();

  leaf u_leaf (
    .in_bus  (lane_if),
    .out_bus (sum_if.master)
  );

  assign o_eop  = sum_if.data.info.eop;
  assign o_uuid = sum_if.data.info.uuid;
endmodule

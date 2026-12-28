module leaf (
  wb_if.slave  in_bus [`NAV_LANES],
  wb_if.master out_bus
);
  assign out_bus.data.info.uuid = in_bus[0].data.info.uuid;
endmodule

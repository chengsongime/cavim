class my_test extends base_test #(
  .CFG_T(my_cfg),
  .ENV_T(my_env)
);
  `uvm_component_utils(my_test)
  extern function void report(
    int code
  );
  function void build(
    input int n
  );
`ifdef SIM_ONLY
    n = 1;
`endif
    super.build(n);
  endfunction
endclass

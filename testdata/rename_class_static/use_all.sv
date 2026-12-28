module use_all;
  import cfg_pkg::*;
  cfg::cnt_t count;
  int a, b;
  initial begin a = cfg::get(); b = util#(3)::get(); cfg::hits = 0; end
  int c = other_pkg::cfg::get();
endmodule

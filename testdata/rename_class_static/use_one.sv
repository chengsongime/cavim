module use_one;
  import cfg_pkg::cfg;
  cfg::cnt_t count;
  int a, b;
  initial begin a = cfg::get(); b = cfg_pkg::cfg::get(); cfg::hits = 0; end
  other_pkg::cfg::cnt_t other = other_pkg::cfg::cnt_t'(other_pkg::cfg::hits);
endmodule

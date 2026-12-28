package cfg_pkg;
  class cfg;
    typedef logic [3:0] cnt_t;
    static int hits;
    static function int get(); hits = hits + 1; return hits; endfunction
  endclass
  class util #(int N = 1);
    static function int get(); return N; endfunction
  endclass
endpackage

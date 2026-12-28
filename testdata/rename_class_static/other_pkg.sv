package other_pkg;
  class cfg;
    typedef logic [7:0] cnt_t;
    static int hits;
    static function int get(); return hits; endfunction
  endclass
endpackage

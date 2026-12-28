package types_pkg;
    typedef struct packed { logic v; logic mm; } in_t;
    typedef struct packed { in_t sub; in_t [1:0] ar; } out_t;
    typedef in_t row_t [3];
endpackage

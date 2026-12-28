" A closing } goes back to the line of its {, and the code after it goes on at
" that level (typedef enum / struct, constraints, concatenations over several
" lines); 'end' after a statement that ends in a bracket loses one level only.
execute 'source' fnameescape(expand('<sfile>:p:h') . '/lib.vim')

" Typed line by line, then flattened and re-indented: the same text.
function! s:both(want, label) abort
  enew!
  setlocal filetype=systemverilog shiftwidth=2 softtabstop=2 expandtab
  call feedkeys('i' . join(map(copy(a:want), 'trim(v:val)'), "\<CR>") . "\<Esc>", 'xt')
  call TEqual(getline(1, '$'), a:want, a:label . ', typed')
  call setline(1, map(copy(a:want), 'trim(v:val)'))
  normal! gg=G
  call TEqual(getline(1, '$'), a:want, a:label . ', gg=G')
  bwipeout!
endfunction

call s:both([
      \ 'package p;',
      \ '  typedef enum logic [1:0] {',
      \ '    IDLE,',
      \ '    RUN  // running }',
      \ '  } state_t;',
      \ '  typedef struct packed {',
      \ '    logic [7:0] data;',
      \ '    struct packed {',
      \ '      logic a;',
      \ '    } sub;',
      \ '    logic last;',
      \ '  } beat_t;  // one beat',
      \ '  typedef union {',
      \ '    int i; } u_t;',
      \ '  localparam A = 1;',
      \ 'endpackage'], 'typedefs in a package')

call s:both([
      \ 'module m;',
      \ '  typedef enum {A, B} e_t;',
      \ '  typedef enum logic',
      \ '  {',
      \ '    C',
      \ '  } f_t;',
      \ '  state_t st, nx;',
      \ '  assign x = {',
      \ '    a,',
      \ '    b',
      \ '  };',
      \ '  assign y = {a,',
      \ '    b, c};',
      \ '  assign z = 1;',
      \ '  localparam string S[2] = ''{',
      \ '    "}",',
      \ '    "b"',
      \ '  };',
      \ '  always_comb begin',
      \ '    {q, r} = {c,',
      \ '      d};',
      \ '    s = 1;',
      \ '    v = {c,',
      \ '      d};',
      \ '  end',
      \ '  always_comb begin',
      \ '    f(a,',
      \ '      b);',
      \ '  end',
      \ 'endmodule'], 'module: typedefs, concatenations, ends')

call s:both([
      \ 'class c;',
      \ '  constraint k_c {',
      \ '    if (a) {',
      \ '      x == 1;',
      \ '    } else {',
      \ '      x inside {1, 2};',
      \ '    }',
      \ '    y == 1;',
      \ '  }',
      \ '  covergroup cg;',
      \ '    coverpoint x {',
      \ '      bins lo = {[0:3]};',
      \ '    }',
      \ '  endgroup',
      \ 'endclass'], 'constraint and covergroup')

" The items of a list after a closing one: no level more for each.
call s:both([
      \ 'module m;',
      \ '  SUB u_sub (',
      \ '    .a({w_a,',
      \ '    w_b}),',
      \ '    .b(w_c)',
      \ '  );',
      \ '  localparam cfg_t CFG [2] = ''{',
      \ '    ''{',
      \ '    a: 1',
      \ '    },',
      \ '    ''{',
      \ '    a: 2',
      \ '    }, // the last but one',
      \ '    ''{',
      \ '    a: 3',
      \ '    }',
      \ '  };',
      \ '  SUB u_s2 (',
      \ '    .a (',
      \ '    w_a',
      \ '    ),',
      \ '    .b (w_b),',
      \ '    .c (w_c)',
      \ '  );',
      \ 'endmodule'], 'list items')

" A { in a block comment does not count; the file starts far above.
call s:both(['module m;', '  /* { */', '  typedef struct {'] + repeat(['    logic a;'], 200) + ['  } t;', '  t v;', 'endmodule'],
      \ 'long struct')

" Names differ from keywords by case only.
set ignorecase
call s:both(['module m;', '  MODULE u_a (.a(a));', '  always_comb begin', '    x = do_it || DO;', '    y = a ||', '      b;', '  end', 'endmodule'], 'ignorecase')
set noignorecase

call TDone('test_indent_brace')

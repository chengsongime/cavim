" The SV indent expression keeps no state from one file, or one
" run, to the next (the open-statement flag), and a block comment closed in
" the middle of a line ends the comment for the lines after it.
execute 'source' fnameescape(expand('<sfile>:p:h') . '/lib.vim')

let s:dir = tempname()
call mkdir(s:dir)
let s:a = ['module a;', '  assign x = a +', '    b;', 'endmodule']
let s:b = ['module b;', '  always_comb begin', '    if (c) begin', '      y = 1;', '    end',
      \ '  end', 'endmodule']
let s:c = ['module c;', '  /* note', '  more', '  */ wire y;', '  wire z;', '  always_comb begin',
      \ '    z = y;', '  end', 'endmodule']

function! s:reindent(name, want) abort
  execute 'edit!' fnameescape(s:dir . '/' . a:name)
  setlocal shiftwidth=2 expandtab
  call setline(1, map(copy(a:want), 'trim(v:val)'))
  silent! execute '2,$delete _'
  call setline(1, map(copy(a:want), 'trim(v:val)'))
  normal! gg=G
  return getline(1, '$')
endfunction

call s:reindent('a.sv', s:a)
call TEqual(s:reindent('b.sv', s:b), s:b, 'after a file ending in a continued assignment: b indents right the first time')
call TEqual(s:reindent('b.sv', s:b), s:b, 'and the second time')
let s:first = s:reindent('a.sv', s:a)
call TEqual(s:reindent('a.sv', s:a), s:first, 'same file twice: same result')
call TEqual(s:reindent('c.sv', s:c), s:c, 'comment closed mid-line: the code after it indents normally')
call s:reindent('c.sv', s:c)
call TEqual(s:reindent('b.sv', s:b), s:b, 'after that file: b still right')

" typing: the open statement still dedents the end that closes it
enew!
setlocal filetype=systemverilog shiftwidth=2 expandtab
execute "normal! imodule t;\ralways_comb begin\rx = a +\rb;\rend\rendmodule\<Esc>"
call TEqual(getline(1, '$'), ['module t;', '  always_comb begin', '    x = a +', '      b;', '  end', 'endmodule'],
      \ 'typed: continuation and its end as before')

call TDone('test_indent_state')

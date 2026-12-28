" AutoWire right after the start of a project that no index cache knows yet:
" half an index is not "the module is not in the project".
execute 'source' fnameescape(expand('<sfile>:p:h') . '/lib.vim')

" Enough files before the child that its index entry comes late.
let s:dir = tempname()
call mkdir(s:dir . '/rtl', 'p')
let s:body = map(range(1500), 'printf("  assign w[%d] = a ^ (b & %d);", v:val, v:val)')
let s:files = []
for s:i in range(1, 60)
  let s:name = printf('big%02d', s:i)
  call writefile(['module ' . s:name . '(input a, input b);', '  wire [1499:0] w;'] + s:body + ['endmodule'],
        \ s:dir . '/rtl/' . s:name . '.v')
  call add(s:files, 'rtl/' . s:name . '.v')
endfor
call writefile(['module kid (output logic [7:0] q, input logic d);', 'endmodule'], s:dir . '/rtl/kid.sv')
call writefile(['module top;', '  kid u_kid (.q(kid_q), .d(1''b0));', 'endmodule'], s:dir . '/top.sv')
call writefile(s:files + ['rtl/kid.sv', 'top.sv'], s:dir . '/filelist.f')
call writefile(['[design]', 'vcode = "filelist.f"'], s:dir . '/lazyverilog.toml')

execute 'edit' fnameescape(s:dir . '/top.sv')
call TTrue(TWaitForServer(), 'server ready')
call cursor(2, 3)
let s:ok = cavim#codeaction#autowire()
call TEqual(s:ok, 1, 'autowire right after the start')
call TMatch(join(getline(1, '$'), "\n"), 'logic \[7:0\] kid_q;', 'the width of the child is known')

call TDone('test_autowire_start')

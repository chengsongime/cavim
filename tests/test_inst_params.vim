" An instance with its parameters on lines of their own: the cursor goes to the instance
" name all the same.  :CvRename says what it did, :CvTreeElab names itself.
execute 'source' fnameescape(expand('<sfile>:p:h') . '/lib.vim')
let s:dir = tempname()
call mkdir(s:dir)
call writefile(['[design]', 'vcode = "files.f"', '[autoinst]', 'parameters = "all"', '[format]', 'indent_size = 4', 'column_limit = 100', '[format.instance]', 'align = true'], s:dir . '/lazyverilog.toml')
call writefile(['leaf.sv', 'top.sv'], s:dir . '/files.f')
call writefile(['module LEAF #(', '    parameter ADDRESS_WIDTH_OF_THE_PORT = 1,', '    parameter DATA_WIDTH_OF_THE_PORT = 2,', '    parameter NUMBER_OF_THE_ENTRIES = 3,', '    parameter ALMOST_FULL_THRESHOLD = 4', ') (',
      \ '    input  logic clk,', '    output logic q', ');', '    assign q = clk;', 'endmodule'], s:dir . '/leaf.sv')
call writefile(['module TOP (input logic clk, output logic q);', '    logic en_a;', '', '    assign en_a = clk;', '    assign q = en_a;', 'endmodule'], s:dir . '/top.sv')
execute 'edit' fnameescape(s:dir . '/top.sv')
call TTrue(TWaitForServer(), 'server ready')
for s:i in range(50)
  if index(cavim#inst#modules(), 'LEAF') >= 0
    break
  endif
  sleep 100m
endfor

call cursor(3, 1)
CvInst LEAF U_NEW
call TEqual([line('.'), getline('.')], [9, '    ) U_NEW ('], 'the instance name is below its parameters')
call TEqual(expand('<cword>'), 'U_NEW', 'the cursor is on it')
undo

call cursor(2, 12)
CvRename en_b
call TMatch(execute('messages'), 'Rename: en_a -> en_b, 3 places\n\=$', 'a rename says how many places it changed')
call cavim#ui#echo('-')
CvTreeElab TOP
call TMatch(execute('messages'), 'Usage: :CvTreeElab \[align|noalign\]; it starts at the first module', 'the usage of the command that was typed')
bwipeout!
call TDone('test_inst_params')

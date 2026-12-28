" :CvUpdate with wires: a new output whose name the parent already reads, and nothing
" declares, is connected to that name; :CvAutoWire then declares it above the use.
execute 'source' fnameescape(expand('<sfile>:p:h') . '/lib.vim')
let s:dir = tempname()
call mkdir(s:dir)
call writefile(['[design]', 'vcode = "files.f"', '[format]', 'indent_size = 4', '[format.instance]', 'align = true'], s:dir . '/lazyverilog.toml')
call writefile(['leaf.sv', 'top.sv'], s:dir . '/files.f')
call writefile(['module LEAF (', '    input  logic clk,', '    output logic all_done,', '    output logic other,', '    output logic taken', ');',
      \ '    assign {all_done, other, taken} = {3{clk}};', 'endmodule'], s:dir . '/leaf.sv')
call writefile(['module TOP (', '    input  logic clk,', '    output logic q', ');', '    logic taken;', '    assign taken = clk;',
      \ '    assign q = clk && all_done && taken; // other', '    LEAF U_LEAF (', '        .clk (clk)', '    );', 'endmodule'], s:dir . '/top.sv')
execute 'edit' fnameescape(s:dir . '/leaf.sv')
call TTrue(TWaitForServer(), 'server ready')
call cavim#lsp#wait_parsed(bufnr('%'), 10000)

let g:cavim_last_confirm_preview = []
call cavim#config_set({'test_confirms': [3, 1], 'test_selects': [1, 0]})
CvUpdate LEAF
let s:preview = join(g:cavim_last_confirm_preview, "\n")
let s:text = join(readfile(s:dir . '/top.sv'), "\n")
call TMatch(s:preview, '! all_done is used here and not declared: :CvAutoWire declares it', 'the preview says what is left to do')
call TMatch(s:text, '\.all_done *(all_done *)', 'connected to the name that is read')
call TFalse(s:text =~# '\<\%(wire\|logic\) \+all_done', 'not declared below its use')
call TMatch(s:text, 'wire u_leaf_other;', 'a name only a comment has: a net of its own')
call TMatch(s:text, '\.taken *(u_leaf_taken *)', 'a declared name is not taken')

execute 'edit' fnameescape(s:dir . '/top.sv')
call cavim#lsp#wait_parsed(bufnr('%'), 10000)
call cursor(7, 5)
call cavim#config_set({'test_confirms': [1]})
CvAutoWire
let s:decl = search('^\s*logic\s\+all_done\s*;', 'nw')
call TTrue(s:decl > 0 && s:decl < search('assign q', 'nw'), 'AutoWire declares it above the use')
call TDone('test_update_used_name')

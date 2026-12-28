" AutoWire and the code-action menu in a Verilog-2005 file (.v): nets are
" wire, always-block targets reg, widths come from the driving expression,
" the new lines line up with the declarations above them, and the
" SystemVerilog-only always_ff / always_comb templates are not offered.
execute 'source' fnameescape(expand('<sfile>:p:h') . '/lib.vim')

let s:dir = TCopyFixture('autowire_verilog')
execute 'edit' s:dir . '/top.v'
call TTrue(TWaitForServer(), 'server ready')
sleep 400m

let s:lnum = search('assign mix', 'n')
let s:reply = cavim#lsp#rpc('textDocument/codeAction', {
      \ 'textDocument': {'uri': cavim#lsp#buffer_uri()},
      \ 'range': {'start': {'line': s:lnum - 1, 'character': 0},
      \           'end': {'line': s:lnum - 1, 'character': 0}},
      \ 'context': {'diagnostics': []}}, {'handleError': 0})
let s:titles = map(copy(get(s:reply, 'result', [])), 'v:val.title')
call TTrue(index(s:titles, 'AutoWire: declare missing signals') >= 0, 'AutoWire offered')
call TEqual(filter(copy(s:titles), 'v:val =~# "always_ff\\|always_comb"'), [], 'no SystemVerilog templates in a .v file')

call cursor(s:lnum, 1)
let g:cavim.test_confirms = [1]
call TEqual(cavim#codeaction#autowire(), 1, 'autowire applied')
let s:keep = index(getline(1, '$'), 'wire             keep;')
call TEqual(getline(s:keep + 2, s:keep + 6), [
      \ 'wire [7:0]  mix;',
      \ 'wire        same;',
      \ 'wire [15:0] wide;',
      \ 'reg [7:0]   q_reg;',
      \ ''], 'wire/reg with driving widths, a concatenation adds up, one blank line')
call TEqual(getline(s:keep + 7), 'assign mix  = a & b;', 'statements follow')
call TFalse(join(getline(1, '$'), "\n") =~# '\<logic\>', 'no logic keyword in a Verilog file')
call TDone('test_autowire_verilog')

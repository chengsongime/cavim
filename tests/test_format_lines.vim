" :Format asks the server for the lines that changed ('lines') and replaces
" those: the text is the one the WorkspaceEdit gives, and marks, signs and text
" properties of the other lines stay.
execute 'source' fnameescape(expand('<sfile>:p:h') . '/lib.vim')
set nomore
let s:dir = tempname()
call mkdir(s:dir, 'p')
let s:unit = ['module   u%d(input clk,input [3:0]a, output reg [3:0] q);', 'wire x;   wire [3:0] long_name; // é', '',
      \ '', '', 'assign x=a[0]&&a[1];', 'sub #(.W(4)) u_sub(.clk(clk),.a(a),', '   .b(x), .c());',
      \ 'always @(posedge clk) begin if(x) q<=a; else q<=0;', 'end', 'endmodule']
let s:text = []
for s:i in range(60)
  call extend(s:text, map(copy(s:unit), 'v:key ? v:val : printf(v:val, s:i)'))
endfor
call writefile(s:text, s:dir . '/m.sv')
execute 'edit' fnameescape(s:dir . '/m.sv')
call TTrue(TWaitForServer(), 'server ready')
let s:uri = cavim#lsp#buffer_uri()

" What the edit of the same request says.
function! s:want(args) abort
  let l:r = cavim#lsp#execute('lazyverilog.format', [s:uri] + a:args)
  if type(l:r.result) != v:t_dict | return getline(1, '$') | endif
  return cavim#lsp#apply_text_edits_to_lines(getline(1, '$'), values(l:r.result.changes)[0], &eol)
endfunction

let s:r = cavim#lsp#execute('lazyverilog.format', [s:uri, 'full', 0, 0, 'lines'])
call TEqual(sort(keys(s:r.result)), ['count', 'hunks'], 'the server answers with lines')
call TEqual(s:r.result.count, line('$'), 'of this text')

let s:want = s:want(['full'])
let s:mark = search('^module   u30(')
execute s:mark . 'mark a'
call sign_define('CavimT', {'text': '>>'})
call sign_place(1, 'cavim_t', 'CavimT', bufnr('%'), {'lnum': s:mark + 3})
let s:tick = undotree().seq_cur
call TEqual(cavim#format('full', 1, line('$')), 1, 'the buffer changes')
call TEqual(getline(1, '$'), s:want, 'to the text of the edit')
call TTrue(len(s:want) != len(s:text), 'with another number of lines')
call TMatch(getline("'a"), '^module u30(', 'a mark stays on its line')
call TTrue(&modified, 'the buffer is modified')
call TEqual(g:cavim_last_apply, {'saved': [], 'unsaved': [], 'failed': [], 'aborted': ''}, 'the report of an edit')
call TEqual(cavim#format('full', 1, line('$')), 0, 'the second time nothing')
silent undo
call TEqual(getline(1, '$'), s:text, 'one undo takes it all back')

" A range, and the last line without an end.
for [s:from, s:to] in [[1, 1], [12, 20], [650, line('$')]]
  let s:want = s:want(['range', s:from - 1, s:to])
  call cavim#format('range', s:from, s:to)
  call TEqual(getline(1, '$'), s:want, 'lines ' . s:from . ' to ' . s:to)
  silent! undo
endfor
set noeol
let s:want = s:want(['full'])
call cavim#format('full', 1, line('$'))
call TEqual(getline(1, '$'), s:want, 'without an end of line')

" What the server has is this text.
let s:r = cavim#lsp#execute('lazyverilog.preprocessorView', [s:uri, 1, join(getline(1, '$'), "\n")])
for s:i in range(200)
  if type(s:r.result) == v:t_dict | break | endif
  sleep 20m
  let s:r = cavim#lsp#execute('lazyverilog.preprocessorView', [s:uri, 1, join(getline(1, '$'), "\n")])
endfor
call TEqual(type(s:r.result), v:t_dict, 'the server has it')
call TDone('test_format_lines')

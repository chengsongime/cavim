" What a day of writing RTL with it met: the kind of a new file by
" its name, no comment leader on the next line, :cvrename, and reports that make
" room for a result list.
execute 'source' fnameescape(expand('<sfile>:p:h') . '/lib.vim')
set nomore hidden

let s:dir = TCopyFixture('inst')
execute 'cd' fnameescape(s:dir)

" ---- new files ----
for [s:name, s:pat] in [['hub_pkg.sv', 'package HUB_PKG;'], ['apb_if.sv', 'interface APB_IF\>'], ['axi_intf.sv', 'interface AXI_INTF\>'],
      \ ['tb_hub.sv', 'module TB_HUB;'], ['hub_tb.sv', 'module TB_HUB;'], ['hub_tb.v', 'module TB_HUB;'],
      \ ['hub.sv', 'module HUB #('], ['notif.sv', 'module NOTIF #('], ['hub_pkg.v', 'module HUB_PKG #('], ['stb.sv', 'module STB #(']]
  execute 'edit' s:name
  call feedkeys("\<Esc>", 'xt')
  call vsnip#deactivate()
  call TTrue(search('\C^' . s:pat, 'nw') > 0, s:name . ': ' . s:pat . ' in ' . string(filter(getline(1, '$'), 'v:val =~# "^\\(module\\|package\\|interface\\)"')))
  silent %delete _
  setlocal nomodified
endfor

" ---- the line after a comment ----
execute 'edit' s:dir . '/top.sv'
call TTrue(TWaitForServer(), 'server ready')
call TFalse(&formatoptions =~# '[ro]', 'no comment leader by itself: ' . &formatoptions)
call TTrue(&formatoptions =~# 'c', 'the rest of formatoptions stays')
execute "normal! ggO// ---- APB\<CR>input  logic psel,\<Esc>"
call TEqual(getline(1, 2), ['// ---- APB', 'input  logic psel,'], 'a port after a comment line')
silent undo
call cavim#config_set({'comment_continue': 1})
edit
setlocal filetype=systemverilog
call TTrue(&formatoptions =~# 'r', 'comment_continue: as Vim has it')
call cavim#config_set({'comment_continue': 0})

" ---- :cvrename ----
call TTrue(TWaitForServer(), 'server ready again')
call search('\<i_data;')
CvRename i_byte
call TTrue(search('logic \[7:0\] i_byte;', 'nw') > 0, ':cvrename renames')
silent undo
call TEqual(exists(':LspRename'), 2, 'its old name stays')

" ---- a report makes room for a list ----
let s:src = win_getid()
call cavim#ui#preview('Report', ['a', 'b'])
call win_gotoid(s:src)
call setqflist([{'filename': s:dir . '/fifo.sv', 'lnum': 1, 'text': 'x'}])
call cavim#qf#open()
call TEqual(bufwinnr('CavimPreview'), -1, 'the report is closed')
call TEqual(winnr('$'), 2, 'source and list')
call feedkeys('q', 'x')
call TEqual([winnr('$'), win_getid()], [1, s:src], 'q closes the list, back in the source')
lgetexpr ['x']
lopen
call feedkeys('q', 'x')
call TEqual([winnr('$'), win_getid()], [1, s:src], 'a location list, too')

" ---- a syntax error at the end of a file names no token ----
let s:log = ['Error-[SE] Syntax error', '  Following verilog source has syntax error :', '  "a.sv", 4', '',
      \ 'Error-[SE] Syntax error', '  Following verilog source has syntax error :', '  "b.sv", 4: token is ''endmodule''', '']
let s:items = cavim#eda#parse_vcs_log(s:log, '/w')
call TEqual(map(copy(s:items), '[v:val.filename, v:val.lnum]'), [['/w/a.sv', 4], ['/w/b.sv', 4]], 'both places')
call TMatch(s:items[0].text, '^\[SE\] Syntax error: the file ends inside a block', 'end of the file: said so')
call TMatch(s:items[1].text, 'token is ''endmodule''', 'else the token')
call TDone('test_real_use')

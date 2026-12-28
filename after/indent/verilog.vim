" cavim: *.v files in practice contain SystemVerilog and get the
" SV syntax and matchit pairs (after/syntax, after/ftplugin); give them the
" (patched) SV indent too, instead of Vim's GetVerilogIndent(), which indents
" after `ifdef and never lines ");" up with its "(".  'filetype' stays verilog.
if &l:indentexpr ==# 'GetVerilogIndent()'
  let s:did = b:did_indent
  unlet b:did_indent
  runtime indent/systemverilog.vim
  let b:did_indent = s:did
endif
" Indent module bodies as the project's :cvformat does (lazyverilog.toml).
call cavim#toml#apply_indent()

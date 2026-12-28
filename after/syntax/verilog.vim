" cavim additions to the built-in Verilog/SystemVerilog syntax.
" (syntax/systemverilog.vim includes syntax/verilog.vim, so this file runs
" for both filetypes.)

" *.v files in practice contain SystemVerilog: use the SV syntax for them.
" 'filetype' stays verilog, so FileType verilog hooks are unaffected.
if &syntax ==# 'verilog' && !exists('b:cv_sv_syntax')
  let b:cv_sv_syntax = 1
  syntax clear
  unlet! b:current_syntax
  runtime! syntax/systemverilog.vim
  unlet b:cv_sv_syntax
  finish
endif

" Any `macro use (`uvm_info, `MY_DEF), not only the built-in directives.
syn match verilogGlobal "`\h\w*\>"
" Time literals (#10ns, #1.5us) and 1step.
syn match verilogNumber "\<\d[0-9_]*\%(\.[0-9_]\+\)\=[fpnum]\=s\>"
syn keyword verilogNumber 1step
" Escaped identifiers (\bus$weird ) are plain names, not $system tasks.
syn match verilogEscIdent "\\\S\+\s\@="

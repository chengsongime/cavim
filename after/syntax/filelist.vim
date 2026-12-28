" A list of files for the simulator (*.f): comments, options, variables.
if exists('b:current_syntax')
  finish
endif
syntax match filelistComment "\%(^\|\s\)//.*$\|^\s*#.*$"
syntax region filelistComment start="/\*" end="\*/"
syntax match filelistOption "^\s*\zs[-+]\h[^[:blank:]+=]*"
syntax match filelistVariable "\$\%(\w\+\|{\w\+}\|(\w\+)\)"
highlight default link filelistComment Comment
highlight default link filelistOption Statement
highlight default link filelistVariable Identifier
let b:current_syntax = 'filelist'

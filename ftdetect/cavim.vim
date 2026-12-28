" Filetype detection for Cavim.
augroup cavim_ftdetect
  autocmd!
  autocmd BufNewFile,BufRead *.sv,*.svh setfiletype systemverilog
  autocmd BufNewFile,BufRead *.v,*.vh,*.vi,*.vinc,*.vlib setfiletype verilog
  " Vim takes *.f for Fortran.
  autocmd BufNewFile,BufRead *.f,*.F,*.vf if cavim#ftdetect#filelist() | set filetype=filelist | endif
augroup END

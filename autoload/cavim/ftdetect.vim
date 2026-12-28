" Verilog headers named *.h (OpenC910's cpu_cfig.h: `define lines, listed in the
" filelist).  The first line of code decides, so a C header is left at its
" "#ifndef" or "#pragma", and no Verilog line looked for here can stand there in C.
if exists('g:autoloaded_cavim_ftdetect')
  finish
endif
let g:autoloaded_cavim_ftdetect = 1

" A directive, a constant with its value, a declaration with a [range], an
" assignment, or the head of a module.
let s:verilog = '\C^\s*\%(`\h\|\%(parameter\|localparam\)\>.*=\|'
      \ . '\%(input\|output\|inout\|wire\|reg\|logic\)\s\+\%(signed\s\+\)\=\[\|assign\s\+\S\+\s*=\|module\s\+\h\w*\s*[#(;]\)'

" Licence texts are shorter than this; a longer comment is not read on.
let s:max = 300

" Whether the first line of code of the current buffer is Verilog.
function! cavim#ftdetect#verilog_header() abort
  let l:comment = 0
  for l:line in getline(1, s:max)
    while 1
      if l:comment
        let l:end = matchend(l:line, '\*/')
        if l:end < 0
          break
        endif
        let l:line = l:line[l:end :]
        let l:comment = 0
      endif
      let l:start = matchend(l:line, '^\s*/\*')
      if l:start < 0
        break
      endif
      let l:line = l:line[l:start :]
      let l:comment = 1
    endwhile
    if !l:comment && l:line !~# '^\s*\%(//.*\)\=\r\=$'
      return l:line =~# s:verilog
    endif
  endfor
  return 0
endfunction

" Whether the current buffer is a list of Verilog files (*.f): an empty file, or
" the first line that is no comment has an option or the name of such a file.
function! cavim#ftdetect#filelist() abort
  let l:remarks = 0
  for l:line in getline(1, s:max)
    let l:line = trim(l:line)
    if empty(l:line)
      continue
    elseif l:line =~# '^\%(//\|#\|/\*\)'
      let l:remarks = 1
      continue
    endif
    return l:line =~# '^\%(+\h\w*+\|-\h\w*\)' || l:line =~# '^\S\+\.\%(s\=vh\=\|vp\|svp\|vlib\|f\|vf\)\%(\s*//.*\)\=$'
  endfor
  return l:remarks || line('$') == 1 && empty(getline(1))
endfunction

" A Verilog *.h (also *.vi, *.vinc, *.vlib) buffer gets what plugin/cavim.vim gives *.vh by its name, in
" autocommands of its own: C headers pay nothing for it.
function! cavim#ftdetect#attach_header() abort
  augroup cavim_header
    autocmd! * <buffer>
    autocmd BufEnter <buffer> call cavim#preproc#schedule(bufnr('%')) | call cavim#tree#sync()
    autocmd BufEnter,TextChanged,InsertLeave <buffer> call cavim#inlay#schedule(bufnr('%'))
    autocmd TextChanged,InsertLeave,BufWritePost <buffer> call cavim#preproc#refresh_all()
    autocmd BufWinEnter <buffer> call cavim#fold#setup_window()
    autocmd BufWritePre <buffer> call cavim#on_will_save()
    autocmd CompleteDone <buffer> call cavim#inst#complete_done()
    " ":set filetype=c" ends it.
    autocmd FileType <buffer> if &filetype !=# 'verilog' && &filetype !=# 'systemverilog'
          \ | execute 'autocmd! cavim_header * <buffer>' | endif
  augroup END
endfunction

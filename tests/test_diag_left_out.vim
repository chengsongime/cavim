" A file with more diagnostics than are shown: the errors and what the compiler
" says are among those, and the status line says how many more there are.
execute 'source' fnameescape(expand('<sfile>:p:h') . '/lib.vim')
set nomore
let s:dir = tempname()
call mkdir(s:dir, 'p')
call writefile(['[design]', 'vcode = "design.f"', '[compilation]', 'background_compilation = true',
      \ '[lint.style]', 'enable = true', 'trailing_whitespace = true'], s:dir . '/lazyverilog.toml')
call writefile(['w.sv'], s:dir . '/design.f')
call writefile(['module w; '] + map(range(300), '"  wire sig_" . v:val . "; "')
      \ + ['  assign sig_0 = undeclared_thing;', 'endmodule'], s:dir . '/w.sv')
execute 'edit' fnameescape(s:dir . '/w.sv')
call TTrue(TWaitForServer(), 'server ready')
let s:shown = LspOptionsGet().maxDiagnostics
function! s:wait(pattern) abort
  let l:start = reltime()
  while cavim#ui#status_diag() !~# a:pattern && reltimefloat(reltime(l:start)) < 30
    sleep 20m
  endwhile
  return cavim#ui#status_diag()
endfunction
call TEqual(s:wait('E:1'), printf(' [E:1 W:%d +%d]', s:shown - 1, 302 - s:shown), 'the error, and how many there are')
call TEqual(len(lsp#diag#GetDiagsForBuf(bufnr('%'))), s:shown, 'as many as are shown')
call TEqual(filter(map(copy(lsp#diag#GetDiagsForBuf(bufnr('%'))), 'v:val.severity == 1 ? v:val.range.start.line : -1'), 'v:val >= 0'),
      \ [301], 'on its line')

" Another buffer has its own number, and with fewer there is none.
new
call TEqual(cavim#ui#status_diag(), '', 'nothing for an empty buffer')
bwipeout!
silent 102,301delete _
call TEqual(s:wait('E:1 W:\d*]'), ' [E:1 W:101]', 'all of them are shown')
call TDone()

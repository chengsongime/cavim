" An answer that comes right behind a long list of diagnostics arrives.  With
" ch_evalexpr() Vim had both in its buffer, waited for more to come and gave up
" after 2 s: gd, gr and rename right after an edit found nothing in a file with
" thousands of lint messages.
execute 'source' fnameescape(expand('<sfile>:p:h') . '/lib.vim')
set nomore
" The server sends no more than the client shows, and learns that when it starts:
" let it send all.
let s:shown = LspOptionsGet().maxDiagnostics
call LspOptionsSet({'maxDiagnostics': 20000})
let s:dir = tempname()
call mkdir(s:dir, 'p')
call writefile(['[lint.style]', 'enable = true', 'trailing_whitespace = true'], s:dir . '/lazyverilog.toml')
call writefile(['module m;', '  wire a;', '  wire b = a;'] + map(range(12000), '"  wire sig_" . v:val . "; "')
      \ + ['endmodule'], s:dir . '/m.sv')
execute 'edit' fnameescape(s:dir . '/m.sv')
call TTrue(TWaitForServer(), 'server ready')
call LspOptionsSet({'maxDiagnostics': s:shown})
for s:i in range(200)
  if !empty(lsp#diag#GetDiagsForBuf(bufnr('%'))) | break | endif
  sleep 50m
endfor
call TTrue(!empty(lsp#diag#GetDiagsForBuf(bufnr('%'))), 'messages are there')
for s:i in range(6)
  call append(0, '// line ' . s:i)
  call cursor(search('^  wire b = a'), 12)
  let s:at = {'textDocument': {'uri': cavim#lsp#buffer_uri()}, 'context': {'includeDeclaration': v:true},
        \ 'position': {'line': line('.') - 1, 'character': 11}}
  let s:r = cavim#lsp#server().fn.rpc('textDocument/references', s:at)
  call TEqual(len(get(s:r, 'result', [])), 2, 'edit ' . s:i . ': both references')
endfor
call TDone('test_reply_behind_diagnostics')

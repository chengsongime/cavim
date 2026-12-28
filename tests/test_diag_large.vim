" Taking down the diagnostics goes over the lines of the buffer once, not once
" for each of the eight property types: in a file of 62000 lines each time took
" 4 ms, and the server sends diagnostics after every edit.
execute 'source' fnameescape(expand('<sfile>:p:h') . '/lib.vim')
set nomore
execute 'edit' fnameescape(tempname() . '.sv')
call setline(1, ['module m;'] + map(range(60000), '"  wire sig_" . v:val . ";"') + ['endmodule'])
call TTrue(TWaitForServer(), 'server ready')
let s:bnr = bufnr('%')
let s:types = []
for s:kind in ['VirtualText', 'Inline']
  for s:sev in ['Error', 'Warning', 'Info', 'Hint']
    call add(s:types, 'LspDiag' . s:kind . s:sev)
  endfor
endfor
function! s:ms(code) abort
  let l:best = 1.0e9
  for l:i in range(7)
    let l:t = reltime()
    execute a:code
    let l:best = min([l:best * 1000, reltimefloat(reltime(l:t)) * 1.0e6]) / 1000.0
  endfor
  return l:best
endfunction
let s:one = s:ms('call prop_remove({"type": "LspDiagInlineError", "bufnr": s:bnr, "all": 1})')
let s:all = s:ms('call lsp#diag#DiagsRefresh(s:bnr, 1)')
call TTrue(s:all < 4 * s:one, printf('all types: %.1f ms, one alone: %.1f ms', s:all, s:one))

for s:i in range(len(s:types))
  call prop_add(100 + s:i, 3, s:types[s:i] =~# 'Text' ? {'type': s:types[s:i], 'bufnr': s:bnr, 'text': 'x'}
        \ : {'type': s:types[s:i], 'bufnr': s:bnr, 'length': 4})
endfor
call TEqual(len(prop_list(1, {'bufnr': s:bnr, 'end_lnum': -1, 'types': s:types})), 8, 'one of each type')
call lsp#diag#DiagsRefresh(s:bnr, 1)
call TEqual(prop_list(1, {'bufnr': s:bnr, 'end_lnum': -1, 'types': s:types}), [], 'all are gone')

" The server sends no more diagnostics than the client shows.
let s:dir = tempname()
call mkdir(s:dir, 'p')
call writefile(['[lint.style]', 'enable = true', 'trailing_whitespace = true'], s:dir . '/lazyverilog.toml')
call writefile(['module w;'] + map(range(1000), '"  wire sig_" . v:val . "; "') + ['endmodule'], s:dir . '/w.sv')
let s:sent = []
let s:fn = cavim#lsp#server().fn
let s:Notif = s:fn.processNotif
function! s:notif(msg) abort
  if a:msg.method ==# 'textDocument/publishDiagnostics' && a:msg.params.uri =~# 'w\.sv$'
    call add(s:sent, len(a:msg.params.diagnostics))
  endif
  return s:Notif(a:msg)
endfunction
let s:fn.processNotif = function('s:notif')
execute 'edit' fnameescape(s:dir . '/w.sv')
for s:i in range(500)
  if !empty(s:sent) && !empty(lsp#diag#GetDiagsForBuf(bufnr('%'))) | break | endif
  sleep 20m
endfor
call TEqual(get(s:sent, 0, -1), LspOptionsGet().maxDiagnostics, 'as many as are shown')
call TEqual(len(lsp#diag#GetDiagsForBuf(bufnr('%'))), LspOptionsGet().maxDiagnostics, 'and those are there')
let s:fn.processNotif = s:Notif
call TDone('test_diag_large')

" The diagnostic of the cursor's line is shown in the
" command line, or with the option diag_virtual_text after every line, one per
" line (the most severe, "(+N)" for the rest, truncated, never wrapped), and ]d / [d / <leader>d are buffer mappings that
" follow the `mappings` option.
execute 'source' fnameescape(expand('<sfile>:p:h') . '/lib.vim')

let s:dir = TCopyFixture('lint')
let s:file = s:dir . '/m_top.sv'
execute 'edit' fnameescape(s:file)
call TTrue(TWaitForServer(), 'server ready')
let s:bnr = bufnr('%')
" the server's first diagnostics (line 3), so they cannot replace ours later
for _ in range(100)
  if !empty(sign_getplaced(s:bnr, {'group': 'LSPDiag'})[0].signs) | break | endif
  sleep 100m
endfor
call TTrue(!empty(sign_getplaced(s:bnr, {'group': 'LSPDiag'})[0].signs), 'server diagnostics arrived')

" --- options -------------------------------------------------------------
call TEqual(LspOptionsGet().showDiagWithVirtualText, v:false, 'default: no text after the lines')
call TEqual(cavim#config().auto_complete, 1, 'default: the menu opens while typing')
call TEqual(LspOptionsGet().autoComplete, v:true, 'as yegappan/lsp has it')
call TEqual(cavim#diag_options({'diag_virtual_text': 0}),
      \ {'showDiagWithVirtualText': v:false}, 'diag_virtual_text = 0: no text after the line')

" --- one text per line ---------------------------------------------------
function! s:texts(lnum) abort
  return map(filter(prop_list(a:lnum, {'bufnr': s:bnr}), 'has_key(v:val, "text")'),
        \ '[v:val.type, v:val.text]')
endfunction
" line 6 gets a warning, an error and an info; line 8 a single hint
let s:diags = []
for [s:sev, s:msg] in [[2, 'warn one'], [1, 'the error'], [3, 'info one']]
  call add(s:diags, {'range': {'start': {'line': 5, 'character': 4}, 'end': {'line': 5, 'character': 8}},
        \ 'severity': s:sev, 'source': 'test', 'message': s:msg})
endfor
call add(s:diags, {'range': {'start': {'line': 7, 'character': 4}, 'end': {'line': 7, 'character': 8}},
      \ 'severity': 4, 'source': 'test', 'message': 'lonely hint'})

" By default: the command line, for the line the cursor comes to.
function! s:bottom() abort
  redraw
  return trim(join(map(range(1, v:echospace), 'screenstring(&lines, v:val)'), ''))
endfunction
function! s:go(lnum) abort
  call cursor(a:lnum, 1)
  doautocmd <nomodeline> CursorMoved
  return s:bottom()
endfunction
call lsp#diag#DiagNotification(cavim#lsp#server(), cavim#lsp#uri_from_fname(s:file), s:diags, 'push')
call TEqual(len(s:texts(6)), 0, 'default: nothing is written after the line')
call s:go(1)
call TEqual(s:go(6), 'E> the error (+2)', 'the line of the cursor: the most severe, and how many more')
call TEqual(s:go(8), 'H> lonely hint', 'another line: its own')
call TEqual(s:go(9), '', 'a line without any: ours is cleared')
call TEqual(s:go(8), 'H> lonely hint', 'back')
echo 'Lint: 3 violation(s)'
call TEqual(s:go(9), 'Lint: 3 violation(s)', 'the result of a command is not wiped')
call TEqual(s:go(10), 'Lint: 3 violation(s)', 'nor by further moves')
call s:go(6)
echo 'Saved'
doautocmd <nomodeline> CursorMoved
call TEqual(s:bottom(), 'Saved', 'nor written over while the cursor stays in its line')
let s:long = deepcopy(s:diags[3])
let s:long.message = repeat("long 文字\n", 60)
let s:long.severity = 2
call lsp#diag#DiagNotification(cavim#lsp#server(), cavim#lsp#uri_from_fname(s:file), [s:long], 'push')
call s:go(1)
call TMatch(s:go(8), '^W> long .*\.\.\.$', 'a long message is cut')
call TTrue(strdisplaywidth(cavim#diagline#text(s:bnr, 8)) <= v:echospace, 'so that no key has to be pressed')
let s:long.message = 'shorter'
call lsp#diag#DiagNotification(cavim#lsp#server(), cavim#lsp#uri_from_fname(s:file), [s:long], 'push')
call TEqual(s:bottom(), 'W> shorter', 'new diagnostics of the line are shown at once')
call lsp#diag#DiagNotification(cavim#lsp#server(), cavim#lsp#uri_from_fname(s:file), [], 'push')
call TEqual(s:bottom(), '', 'and solved ones go')

" diag_virtual_text = 1
call cavim#config_set({'diag_virtual_text': 1})
call LspOptionsSet(cavim#diag_options(cavim#config()))
let s:o = LspOptionsGet()
call TEqual([s:o.showDiagWithVirtualText, s:o.diagVirtualTextAlign, s:o.diagVirtualTextWrap],
      \ [v:true, 'after', 'truncate'], 'diag_virtual_text = 1: after the line, truncated')
call lsp#diag#DiagNotification(cavim#lsp#server(), cavim#lsp#uri_from_fname(s:file), s:diags, 'push')
let s:t6 = s:texts(6)
call TEqual(len(s:t6), 1, 'three diagnostics on a line: one text after it')
call TEqual(get(s:t6, 0, ['', ''])[0], 'LspDiagVirtualTextError', 'the error is shown')
call TMatch(get(s:t6, 0, ['', ''])[1], 'the error (+2)$', 'with (+2) for the other two')
let s:t8 = s:texts(8)
call TEqual(len(s:t8), 1, 'one diagnostic: one text')
call TMatch(get(s:t8, 0, ['', ''])[1], 'lonely hint$', 'single diagnostic without a count')
call s:go(1)
call TEqual(s:go(6), '', 'and not in the command line as well')
call TEqual(len(sign_getplaced(s:bnr, {'group': 'LSPDiag', 'lnum': 6})[0].signs) > 0, 1,
      \ 'the line still has its sign')

" --- mappings -------------------------------------------------------------
call TMatch(maparg(']d', 'n'), 'LspDiagNextWrap', ']d: next diagnostic')
call TMatch(maparg('[d', 'n'), 'LspDiagPrevWrap', '[d: previous diagnostic')
call TMatch(maparg('<leader>d', 'n'), 'LspDiagShow', '<leader>d: diagnostics list')
call cursor(1, 1)
execute "normal ]d"
call TEqual(line('.'), 6, ']d moves to the first diagnostic line after the cursor')
execute "normal ]d"
call TEqual(line('.'), 8, ']d again: the next one')
execute "normal [d"
call TEqual(line('.'), 6, '[d goes back')
execute "normal \<Bslash>d"
call TTrue(len(filter(getwininfo(), 'v:val.loclist')) > 0, '<leader>d opened the diagnostics list')
lclose

call cavim#config_set({'mappings': 0})
call writefile(readfile(s:file), s:dir . '/copy.sv')
execute 'edit' fnameescape(s:dir . '/copy.sv')
call TEqual([maparg(']d', 'n'), maparg('[d', 'n'), maparg('<leader>d', 'n')], ['', '', ''],
      \ 'mappings = 0: no diagnostic mappings')

call TDone('test_diag_display')

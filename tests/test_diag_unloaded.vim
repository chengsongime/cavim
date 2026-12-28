" Diagnostics that arrive for a file whose buffer is not
" loaded (left with 'nohidden') must not load it.  The refresh runs from a
" channel callback; loading fires the buffer's BufRead autocmds there
" (defaults.vim's `normal! g`"`), which garbles the next key typed into a
" snippet field in Select mode, e.g. the new-file template in gvim.  The
" signs appear when the buffer is shown again.
execute 'source' fnameescape(expand('<sfile>:p:h') . '/lib.vim')

set nohidden
let s:dir = TCopyFixture('lint')
let s:file = s:dir . '/m_top.sv'
" A trailing comment with a 4-byte UTF-8 character, for the column decoding
" of a buffer that is not loaded.
call writefile(readfile(s:file) + ["// \U1d6fc tail"], s:file)
let s:last = len(readfile(s:file))

execute 'edit' fnameescape(s:file)
call TTrue(TWaitForServer(), 'server ready')
let s:top = bufnr('%')
let s:srv = cavim#lsp#server()
call TEqual(s:srv.posEncoding, 8, 'server columns are UTF-8 bytes')

function! s:signs(bnr) abort
  return map(copy(sign_getplaced(a:bnr, {'group': 'LSPDiag'})[0].signs), 'v:val.lnum')
endfunction
function! s:wait_signs(bnr, lnum) abort
  for _ in range(100)
    if index(s:signs(a:bnr), a:lnum) >= 0
      return 1
    endif
    sleep 100m
  endfor
  return 0
endfunction
call TTrue(s:wait_signs(s:top, 3), 'server diagnostics placed while the buffer is shown')

let g:reads = 0
execute 'autocmd BufReadPost' fnameescape(s:file) 'let g:reads += 1'

" Leave the file: with 'nohidden' its buffer is unloaded.
enew
call TFalse(bufloaded(s:top), 'm_top.sv unloaded after :enew')

" The server republishes the file's diagnostics (as it does whenever another
" file of the project changes): one diagnostic on line 6, and one on "tail"
" in the last line, byte columns 8..12 = character columns 5..9.
let s:diags = [
      \ {'range': {'start': {'line': 5, 'character': 4}, 'end': {'line': 5, 'character': 8}},
      \  'severity': 2, 'source': 'test', 'message': 'injected while unloaded'},
      \ {'range': {'start': {'line': s:last - 1, 'character': 8}, 'end': {'line': s:last - 1, 'character': 12}},
      \  'severity': 2, 'source': 'test', 'message': 'after a 4-byte character'}]
call lsp#diag#DiagNotification(s:srv, cavim#lsp#uri_from_fname(s:file), s:diags, 'push')

call TFalse(bufloaded(s:top), 'diagnostics for an unloaded buffer do not load it')
call TEqual(g:reads, 0, 'no BufReadPost ran from the diagnostics callback')

" Showing the buffer again reads it once and places the stored diagnostic.
execute 'buffer' s:top
call TEqual(g:reads, 1, 'BufReadPost ran once, when the user opened the buffer')
call TTrue(s:wait_signs(s:top, 6), 'stored diagnostic placed when the buffer is shown')
call TTrue(s:wait_signs(s:top, s:last), 'diagnostic on the last line placed on that line')
let s:got = {}
for s:d in lsp#diag#GetDiagsForBuf(s:top)
  let s:got[s:d.message] = [s:d.range.start.line, s:d.range.start.character, s:d.range.end.character]
endfor
call TEqual(s:got, {'injected while unloaded': [5, 4, 8], 'after a 4-byte character': [s:last - 1, 5, 9]},
      \ 'the client kept both diagnostics, columns decoded against the file')
call cursor(s:last, byteidx(getline(s:last), s:got['after a 4-byte character'][1]) + 1)
call TEqual(strpart(getline('.'), col('.') - 1, 4), 'tail', 'decoded column points at "tail"')

call TDone('test_diag_unloaded')

" Server positions use the negotiated encoding (posEncoding: 8 = UTF-8 bytes
" with yegappan/lsp), also in our own commands' edits.  An edit after
" non-ASCII text on the same line lands at the right place.
execute 'source' fnameescape(expand('<sfile>:p:h') . '/lib.vim')

let s:dir = TCopyFixture('codeaction')
execute 'edit' s:dir . '/m_top.sv'
call TTrue(TWaitForServer(), 'server ready')
let s:srv = cavim#lsp#server()
call TEqual(s:srv.posEncoding, 8, 'negotiated UTF-8')

" '/*中文*/ x': 'x' is at byte 11 (UTF-16 unit 7, character 7)
call setline(1, '/*中文*/ x')
let s:uri = cavim#lsp#buffer_uri()
call cavim#lsp#apply_workspace_edit({'changes': {s:uri: [{'range':
      \ {'start': {'line': 0, 'character': 11}, 'end': {'line': 0, 'character': 12}}, 'newText': 'Y'}]}})
call TEqual(getline(1), '/*中文*/ Y', 'UTF-8 columns: the edit replaced x')

call TEqual(cavim#lsp#col_to_byte('/*中文*/ x', 11), 11, 'utf-8: byte column as is')
call TEqual(cavim#lsp#col_to_byte('ab', 9), 2, 'utf-8: clamped to the line')
call TEqual(cavim#lsp#byte_to_col('/*中文*/ x', 12), 12, 'utf-8: back')
let s:saved = s:srv.posEncoding
try
  let s:srv.posEncoding = 16
  call TEqual(cavim#lsp#col_to_byte('/*中文*/ x', 7), 11, 'utf-16: unit 7 = byte 11')
  call TEqual(cavim#lsp#byte_to_col('/*中文*/ x', 12), 8, 'utf-16: back')
  let s:srv.posEncoding = 32
  call TEqual(cavim#lsp#col_to_byte('/*中文*/ x', 7), 11, 'utf-32: character 7 = byte 11')
  call TEqual(cavim#lsp#col_to_byte('/*中文*/ x', 99), strlen('/*中文*/ x'), 'utf-32: clamped')
  call TEqual(cavim#lsp#byte_to_col('/*中文*/ x', 12), 8, 'utf-32: back')
finally
  let s:srv.posEncoding = s:saved
endtry

call TDone('test_encoding')

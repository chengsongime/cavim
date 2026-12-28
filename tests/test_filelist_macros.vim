" Macros carry across a project's filelist in order, as VCS and Verilator
" compile a .f: top.sv uses macros only defines.sv (listed first) defines.
" The open buffer shows no "unknown macro" errors once the background
" compile has run, the macro-generated instance is in the elaborated tree,
" and the design is not reported incomplete.
execute 'source' fnameescape(expand('<sfile>:p:h') . '/lib.vim')
set nomore
let s:dir = TCopyFixture('filelist_macros')
execute 'edit' fnameescape(s:dir . '/top.sv')
call TTrue(TWaitForServer(), 'server ready')
let s:uri = cavim#lsp#buffer_uri()

function! s:errors() abort
  return filter(copy(lsp#diag#GetDiagsForBuf(bufnr('%'))), 'v:val.severity == 1')
endfunction

" Background compilation starts after a debounce; the reparse with the
" inherited macros follows it.
let s:waited = 0
while (get(b:, 'LspDiagsSeq', 0) < 2 || !empty(s:errors())) && s:waited < 20000
  sleep 200m
  let s:waited += 200
endwhile
call TNote('errors: ' . string(map(s:errors(), 'v:val.message')))
call TEqual(len(s:errors()), 0, 'no unknown-macro errors in a file using filelist macros')

let s:r = cavim#lsp#execute('lazyverilog.rtlTreeElab', [s:uri])
call TTrue(s:r.ok, 'elaborated tree answered')
call TMatch(json_encode(get(s:r, 'result', {})), 'u_leaf',
      \ 'macro-generated instance is in the elaborated tree')

let s:u = cavim#lsp#execute('lazyverilog.instanceUpdates', [s:uri, 'leaf'])
call TTrue(s:u.ok, 'instanceUpdates answered')
let s:cur = get(get(s:u, 'result', {}), 'current', get(s:u, 'result', {}))
call TEqual(get(s:cur, 'partial', v:true), v:false, 'design not reported incomplete')

call TDone('test_filelist_macros')

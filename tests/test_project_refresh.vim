" A project's files change without its lazyverilog.toml being saved: a module
" file in a -y directory, a filelist that is not called *.f.
execute 'source' fnameescape(expand('<sfile>:p:h') . '/lib.vim')
set nomore columns=200
let s:dir = TCopyFixture('lint_project') . '/library'
execute 'edit' fnameescape(s:dir . '/top.sv')
call TTrue(TWaitForServer(), 'server ready')

function! s:sources() abort
  let l:res = cavim#lsp#execute('lazyverilog.projectInfo', [cavim#lsp#buffer_uri(), ''])
  return sort(map(copy(l:res.result.files), 'fnamemodify(v:val, ":t")'))
endfunction
" What the server compiles: LintAll's message about the unknown module.
function! s:unknown() abort
  LintAll
  let l:found = filter(map(getqflist(), 'v:val.text'), 'v:val =~# "unknown module"')
  return map(l:found, 'matchstr(v:val, "''\\zs[^'']*")')
endfunction
" The definition of the word at the start of top.sv's line 5, as FILE.
function! s:definition(want) abort
  for l:i in range(100)
    let l:reply = cavim#lsp#rpc('textDocument/definition', {'textDocument': {'uri': cavim#lsp#buffer_uri()},
          \ 'position': {'line': 4, 'character': 5}})
    let l:got = matchstr(string(l:reply), '\C[^/]\+\.sv\ze''')
    if l:got ==# a:want
      break
    endif
    sleep 100m
  endfor
  return l:got
endfunction

call TEqual(s:unknown(), ['cell_a'], 'nowhere yet')

" ---- written in Vim into the -y directory ------------------------------------------
let s:top = bufnr('%')
execute 'edit' fnameescape(s:dir . '/lib/cell_a.sv')
call setline(1, ['module cell_a (', '    input  logic d_i,', '    output logic q_o', ');', '    assign q_o = d_i;', 'endmodule'])
write
execute 'buffer' s:top
" An open file is part of it whether it is listed or not.
execute 'bwipeout' fnameescape(s:dir . '/lib/cell_a.sv')
call TEqual(s:unknown(), [], 'known after :write')
call TEqual(s:definition('cell_a.sv'), 'cell_a.sv', 'and indexed: go to definition')

" ---- the filelist, list.fl ------------------------------------------------------------
execute 'edit' fnameescape(s:dir . '/list.fl')
call setline(2, '-y nolib +libext+.sv')
write
execute 'buffer' s:top
call TEqual(s:unknown(), ['cell_a'], 'the changed filelist counts')
call TEqual(s:definition(''), '', 'go to definition finds it no more')

" ---- outside Vim ----------------------------------------------------------------------
sleep 1100m
call writefile(['top.sv', '-y lib +libext+.sv'], s:dir . '/list.fl')
call TEqual(s:unknown(), [], 'a filelist written by another program')
call TEqual(s:definition('cell_a.sv'), 'cell_a.sv', 'and go to definition')
call TDone('test_project_refresh')

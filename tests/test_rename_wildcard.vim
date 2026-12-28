" Rename through `.*` and into `ifdef branches the configuration leaves out
" (VeeR EL2: 879 `.*`, 690 uses of one type in left-out code).  Both used to
" stay behind silently and the design no longer compiled.
execute 'source' fnameescape(expand('<sfile>:p:h') . '/lib.vim')
set nomore hidden
let s:dir = TCopyFixture('rename_wildcard')
function! s:text(name) abort
  let l:b = bufnr(s:dir . '/' . a:name)
  return join(l:b > 0 && bufloaded(l:b) ? getbufline(l:b, 1, '$') : readfile(s:dir . '/' . a:name), "\n")
endfunction
function! s:rename(file, pattern, to, uses, notice) abort
  execute 'edit' fnameescape(s:dir . '/' . a:file)
  call TTrue(TWaitForServer(), 'server ready ' . a:file)
  call cursor(1, 1)
  call search(a:pattern)
  " The project is indexed once every file that uses the name is found.
  for l:i in range(200)
    let l:r = cavim#lsp#rpc('textDocument/references', {'textDocument': {'uri': cavim#lsp#buffer_uri()},
          \ 'position': {'line': line('.') - 1, 'character': col('.') - 1}, 'context': {'includeDeclaration': v:true}}, {'handleError': 0})
    if len(get(l:r, 'result', [])) >= a:uses | break | endif
    sleep 50m
  endfor
  messages clear
  let l:out = execute('LspRename ' . a:to)
  " The server's notice is a notification: it can arrive after the edit.
  for l:i in range(a:notice ? 100 : 0)
    if execute('messages') =~# 'Rename: \d' | break | endif
    sleep 50m
  endfor
  let l:out .= execute('messages')
  silent wall
  return l:out
endfunction
function! s:compiles(label) abort
  if !executable('iverilog')
    call TNote('compile SKIPPED (no iverilog)')
    return
  endif
  for l:define in ['', '-DLOCKSTEP']
    let l:out = system('cd ' . shellescape(s:dir) . ' && iverilog -g2012 -Wall ' . l:define . ' -s TOP -o /dev/null -f design.f 2>&1')
    call TEqual([v:shell_error, l:out], [0, ''], a:label . ' compiles ' . l:define)
  endfor
endfunction

" The net: the child keeps its port, in both configurations.
let s:out = s:rename('top.sv', 'logic \zsbusy', 'stall', 2, 1)
call TMatch(s:text('top.sv'), 'U_LEAF (\.busy(stall), \.\*);', 'net: connection spelled out')
call TMatch(s:text('top.sv'), 'U_SHADOW (\.done(done2), \.busy(stall), \.\*);', 'net: also in the left-out branch')
call TMatch(s:out, 'Rename: 2 `\.\*` got an explicit connection', 'net: said so')
call s:compiles('net')

" The port, second in a comma list.
call s:rename('leaf.sv', 'busy, \zshold', 'freeze', 2, 1)
call TMatch(s:text('top.sv'), 'U_LEAF (\.busy(stall), \.freeze(hold), \.\*);', 'port: connection spelled out')
call TMatch(s:text('leaf.sv'), 'busy & \~freeze', 'port: body follows')
call s:compiles('port')

" A package type used only in the left-out branch.
let s:out = s:rename('pkg.sv', 'flag_t', 'mubi_t', 1, 1)
call TMatch(s:text('top.sv'), 'chip_pkg::mubi_t shadow', 'type: left-out branch follows')
call TMatch(s:out, 'Rename: 1 place(s) in `ifdef branches this configuration leaves out', 'type: said so')
call s:compiles('type')

" A name the module already has: two nets would become one.
let s:before = s:text('top.sv')
let s:out = s:rename('top.sv', 'logic stall, \zshold', 'stall', 2, 0)
call TMatch(s:out, '`stall` is already used in module `TOP`, line 8', 'clash refused with the place')
call TEqual(s:text('top.sv'), s:before, 'clash changes nothing')
call TDone('test_rename_wildcard')

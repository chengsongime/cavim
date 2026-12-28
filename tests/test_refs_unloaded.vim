" `gr` lists one line of each file that uses the module; the files themselves
" stay unloaded.  Loading them ran their autocmds, coloured them and opened
" each in the server: three seconds for a module used in 130 files.  The list
" is the one a loaded buffer gives, whatever the file's encoding.
execute 'source' fnameescape(expand('<sfile>:p:h') . '/lib.vim')
set nomore fileencodings=ucs-bom,utf-8,gb18030,latin1
let s:dir = TCopyFixture('refs_unloaded')
" (git would take the CRs out of the fixture)
call writefile(map(readfile(s:dir . '/dos.sv'), 'v:val . "\r"'), s:dir . '/dos.sv')
execute 'edit' fnameescape(s:dir . '/opened.sv')
call TTrue(TWaitForServer(), 'server ready')
" an unsaved line above the instance: the buffer counts, not the file
call append(1, '    // new')
execute 'split' fnameescape(s:dir . '/leaf.sv')
call cursor(1, 8)

let s:read = []
augroup t_refs
  autocmd BufReadPost *.sv call add(s:read, expand('<afile>:t'))
augroup END

let s:want = [
      \ ['leaf.sv', 1, 8, 'module leaf (input logic a);'],
      \ ['plain.sv', 2, 5, 'leaf u_1 (.a(a));'],
      \ ['plain.sv', 3, 2, 'leaf u_2 (.a(a));'],
      \ ['utf8.sv', 2, 26, '/* 时钟 🙂 é */ leaf u_1 (.a(a));'],
      \ ['gbk.sv', 2, 5, 'leaf u_1 (.a(a)); // 时钟'],
      \ ['dos.sv', 2, 5, 'leaf u_1 ('],
      \ ['opened.sv', 3, 5, 'leaf u_1 (.a(a));']]
function! s:refs() abort
  let l:win = win_getid()
  silent LspShowReferences
  let l:list = map(getloclist(0), '[fnamemodify(bufname(v:val.bufnr), ":t"), v:val.lnum, v:val.col, v:val.text]')
  call win_gotoid(l:win)
  lclose
  return l:list
endfunction
" The server's index can lag behind the start: ask until it is whole.
for s:i in range(200)
  let s:got = s:refs()
  if len(s:got) >= len(s:want) | break | endif
  sleep 50m
endfor
call TEqual(sort(copy(s:got)), sort(copy(s:want)), 'the list')

" gbk.sv alone is loaded: only a buffer knows its encoding
call TEqual(uniq(sort(filter(s:read, 'v:val !=# "gbk.sv"'))), [], 'no other file was loaded')
call TEqual(filter(['plain.sv', 'utf8.sv', 'dos.sv'], 'bufloaded(s:dir . "/" . v:val)'), [], 'and none is')

" from the list to the file, at the instance
call s:refs()
let s:n = index(map(getloclist(0), 'fnamemodify(bufname(v:val.bufnr), ":t")'), 'utf8.sv') + 1
execute 'll' s:n
call TEqual([expand('%:t'), expand('<cword>'), &fileencoding], ['utf8.sv', 'leaf', 'utf-8'], 'the jump')
call TDone('test_refs_unloaded')

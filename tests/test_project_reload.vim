" When the server reads the projects again and when it does not: a library two
" projects share, a library file that holds a module of another name, files and
" tomls that another program writes.
execute 'source' fnameescape(expand('<sfile>:p:h') . '/lib.vim')
set nomore columns=200
if !exists('g:cv_test_cfg')
  " This test again, with a server that keeps what it says: one line for each
  " project it reads.
  let s:dir = resolve(tempname())
  call mkdir(s:dir, 'p')
  call writefile(['#!/bin/sh', 'exec ' . shellescape(g:cavim.lsp_path) . ' "$@" 2>>' . shellescape(s:dir . '/log')],
        \ s:dir . '/server')
  call setfperm(s:dir . '/server', 'rwxr-xr-x')
  call system(printf('%s -Nu %s -i NONE -es --cmd %s -S %s </dev/null', shellescape(v:progpath),
        \ shellescape(g:cv_root . '/tests/minimal.vim'),
        \ shellescape('let g:cv_test_cfg = ' . string({'lsp_path': s:dir . '/server'})),
        \ shellescape(expand('<sfile>:p'))))
  execute v:shell_error ? 'cquit' : 'qall!'
endif
let s:dir = fnamemodify(g:cavim.lsp_path, ':h')
for s:d in ['/a', '/b', '/lib']
  call mkdir(s:dir . s:d, 'p')
endfor
function! s:reads() abort
  return len(filter(readfile(s:dir . '/log'), 'v:val =~# "\\] project "'))
endfunction

let s:toml = ['[design]', 'vcode = "f.f"', '[compilation]', 'background_compilation = true',
      \ '[lint]', 'enable = true', '[lint.style]', 'trailing_whitespace = true']
for s:p in ['a', 'b']
  call writefile([s:p . '.sv', 'other.sv', '-y ../lib +libext+.sv'], s:dir . '/' . s:p . '/f.f')
  call writefile(s:toml, s:dir . '/' . s:p . '/lazyverilog.toml')
  call writefile(['module other_' . s:p . ' (input logic [7:0] d, output logic [3:0] q);', 'assign q = d[3:0];',
        \ 'endmodule'], s:dir . '/' . s:p . '/other.sv')
endfor
call writefile(['module a;', 'cell_a u_a ();', 'logic fifo;', 'endmodule'], s:dir . '/a/a.sv')
call writefile(['module b;', 'endmodule'], s:dir . '/b/b.sv')
call writefile(['module cell_a;', 'endmodule'], s:dir . '/lib/cell_a.sv')
call writefile(['module cell_b;', 'endmodule'], s:dir . '/lib/cell_b.sv')
call writefile(['module FIFO;', 'endmodule'], s:dir . '/lib/fifo.sv')

function! s:lint() abort
  LintAll
  return map(getqflist(), 'fnamemodify(bufname(v:val.bufnr), ":t") . ":" . v:val.lnum . " " . v:val.text')
endfunction
execute 'edit' fnameescape(s:dir . '/b/b.sv')
call TTrue(TWaitForServer(), 'server ready')
execute 'edit' fnameescape(s:dir . '/a/a.sv')
call TEqual(s:lint(), [], 'clean')
let s:n = s:reads()
call TEqual(s:n, 2, 'both projects read')

" cell_a is used here and not in b, and nothing defines `fifo`.
for s:i in range(3)
  call setline(1, 'module a; // ' . s:i)
  write
endfor
call TEqual(s:lint(), [], 'still clean')
call TEqual(s:reads(), s:n, 'saving reads no project again')
call setline(3, 'cell_b u_b ();')
write
call TEqual(s:lint(), [], 'the first use of a library module is found')
call TTrue(s:reads() > s:n, 'by reading the project again')

" ---- a file that is not open, written by another program ------------------------
" Once the background pass has seen the files as they are.
call setline(4, 'wire [3:0] w = 8''hff;')
call append(4, 'endmodule')
write
function! s:diags(bufnr) abort
  return map(copy(lsp#diag#GetDiagsForBuf(a:bufnr)), 'v:val.message')
endfunction
for s:i in range(300)
  if join(s:diags(bufnr('%'))) =~# 'implicit conversion'
    break
  endif
  sleep 100m
endfor
call TTrue(s:i < 299, 'the background pass has finished')
call writefile(['module other_a (input logic [7:0] d, output logic [3:0] q);  ', 'assign q = d;', 'endmodule'], s:dir . '/a/other.sv')
call TEqual(filter(s:lint(), 'v:val =~# "^other"'), ['other.sv:2 implicit conversion truncates from 8 to 4 bits [width-trunc]', 'other.sv:1 [style] trailing whitespace'],
      \ 'LintAll: lint and semantic findings are of the same text')

" ---- the first command after the projects were read again -----------------------------
" The index is empty then: the command waits for it.
let s:n = 400
for s:i in range(s:n)
  call writefile(['module leaf_' . s:i . ';'] + repeat(['wire [7:0] w = 8''d1;'], 50) + ['endmodule'],
        \ s:dir . '/b/leaf_' . s:i . '.sv')
endfor
execute 'buffer' fnameescape(s:dir . '/b/b.sv')
call setline(2, map(range(s:n), '"leaf_" . v:val . " u_" . v:val . " ();"') + ['endmodule'])
write
" The instances whose module's file is known.
function! s:known() abort
  let l:tree = cavim#lsp#execute('lazyverilog.rtlTree', [cavim#lsp#buffer_uri()]).result
  return len(filter(copy(l:tree.children), '!empty(v:val.file)'))
endfunction
for s:i in range(3)
  call writefile(['b.sv', 'other.sv', '-y ../lib +libext+.sv'] + map(range(s:n), '"leaf_" . v:val . ".sv"')
        \ + ['// ' . repeat('x', s:i)], s:dir . '/b/f.f')
  call TEqual(s:known(), s:n, 'the whole tree at once, round ' . s:i)
endfor
CvRescan
call TEqual(s:known(), s:n, 'and after :CvRescan')

" ---- a toml broken and mended by another program -----------------------------------
execute 'badd' fnameescape(s:dir . '/a/lazyverilog.toml')
let s:b = bufnr(s:dir . '/a/lazyverilog.toml')
call bufload(s:b)
execute 'buffer' fnameescape(s:dir . '/a/a.sv')
call writefile(['[design'] + s:toml, s:dir . '/a/lazyverilog.toml')
call s:lint()
call TEqual(len(s:diags(s:b)), 1, 'the toml''s error is a diagnostic')
call writefile(s:toml, s:dir . '/a/lazyverilog.toml')
call s:lint()
call TEqual(len(s:diags(s:b)), 0, 'and gone when it is mended')
call TDone('test_project_reload')

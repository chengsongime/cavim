" A macro of a header is renamed, and :LintAll asks at once: files that take
" the macro from an earlier file of the filelist are read with the new header.
" The table of those macros used to be the one of the last background compile.
execute 'source' fnameescape(expand('<sfile>:p:h') . '/lib.vim')
set nomore hidden
let s:dir = TCopyFixture('header_change')
call cavim#config_set({'lint_all_confirm_files': 0})

function! s:lint() abort
  LintAll
  let l:errors = map(filter(getqflist(), 'v:val.type ==# "E"'),
        \ 'fnamemodify(bufname(v:val.bufnr), ":t") . ":" . v:val.lnum')
  cclose
  return sort(l:errors)
endfunction

execute 'edit' fnameescape(s:dir . '/a.v')
call TTrue(TWaitForServer(), 'server ready')
call TEqual(uniq(s:lint()), [], 'clean before the change')

" ---- the header by hand: b.v, never opened, uses the old name -------------------
execute 'edit' fnameescape(s:dir . '/cfg.vh')
call TEqual(&filetype, 'verilog', 'a header is Verilog')
%s/define A /define A_H /
silent write
call TEqual(uniq(s:lint()), ['b.v:2'], 'the old name in b.v is reported at once')
%s/define A_H /define A /
silent write
call TEqual(s:lint(), [], 'and is fine again at once')

" ---- both by :LspRename, from the file that uses it, nothing saved --------------
execute 'edit' fnameescape(s:dir . '/b.v')
call search('`\zsA')
LspRename WIDE
call TEqual(getline(2), '    assign q = `WIDE;', 'renamed where it is used')
call TEqual(getbufline(bufnr('cfg.vh'), 1), ['`define WIDE 1'], 'and in the header')
call TEqual(s:lint(), [], 'no unknown macro after the rename')
silent wall
call TEqual(s:lint(), [], 'nor once it is saved')

call TDone('test_header_change')

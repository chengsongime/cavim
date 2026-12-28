" With background_compilation = false the lint commands check all the same, and
" what they could not check they say.
execute 'source' fnameescape(expand('<sfile>:p:h') . '/lib.vim')
set nomore columns=250
let s:dir = TCopyFixture('lint_request')
call cavim#config_set({'lint_baseline_dir': s:dir . '/.baseline'})

" The findings a:command lists, as FILE:LINE:TYPE, and what it says.
function! s:run(command) abort
  call setqflist([], ' ', {'title': 'other'})
  messages clear
  execute a:command
  let s:said = execute('messages')
  return map(filter(getqflist(), 'v:val.type !=# "I"'), 'fnamemodify(bufname(v:val.bufnr), ":t") . ":" . v:val.lnum . ":" . v:val.type')
endfunction
function! s:texts() abort
  return join(map(getqflist(), 'v:val.text'), "\n")
endfunction
function! s:diags() abort
  return join(map(lsp#diag#GetDiagsForBuf(bufnr('%')), 'v:val.message'), "\n")
endfunction

" ---- every kind of error ----------------------------------------------------------
execute 'edit' fnameescape(s:dir . '/full/top.v')
call TTrue(TWaitForServer(), 'server ready')
call TEqual(s:run('Lint'), ['top.v:12:E', 'top.v:14:W'], 'Lint: port that does not exist, module that is defined nowhere')
call TMatch(s:texts(), 'nosuch', 'the port')
call TMatch(s:texts(), 'gone', 'the module')
call TMatch(s:said, 'Lint: 2 violation(s)', 'and says how many')
let s:all = ['leaf.v:6:E', 'syntax.v:5:E', 'top.v:12:E', 'leaf.v:5:W', 'top.v:14:W']  " errors first
call TEqual(s:run('LintAll'), s:all, 'LintAll: width, undeclared name and syntax too')
call TMatch(s:texts(), 'undeclared', 'the name')
call TFalse(s:texts() =~# 'WIDTH', 'the macro of the first file of the filelist is known')
call TFalse(s:diags() =~# 'nosuch', 'the editor compiles nothing by itself')
execute 'edit' fnameescape(s:dir . '/full/clean.v')
call TEqual(s:run('Lint'), [], 'a clean file')
call TMatch(s:said, 'Lint: no violations found\n*$', 'is called one')
call append(5, '    wire w_n = nowhere;')
call TEqual(s:run('Lint'), ['clean.v:6:E'], 'Lint right after an edit')
undo
call TEqual(s:run('Lint'), [], 'and after its undo')
call TEqual(s:run('LintBaseline'), s:all, 'LintBaseline')
call append(5, '    wire [1:0] w_n = 3''d7;')
call TEqual(s:run('LintNew'), ['clean.v:6:W'], 'LintNew')
undo
call TEqual(s:run('LintNew'), [], 'LintNew after the undo')
CvInfo
let s:info = join(getbufline(cavim#ui#find_buffer('CavimPreview'), 1, '$'), "\n")
call TMatch(s:info, 'semantic *: in :cvlint and :cvlintall only (background_compilation = false)', ':CvInfo says when it checks')
call cavim#ui#close_preview()

" ---- a top that is not there --------------------------------------------------------
execute 'edit' fnameescape(s:dir . '/typo/top.v')
for s:c in ['Lint', 'LintAll', 'LintBaseline']
  call TEqual(s:run(s:c), [], s:c . ' with a misspelt top')
  call TMatch(s:said, '\[design\]\.top ''topp'' is not a module of this design', s:c . ' names it')
endfor
call TTrue(cavim#profile#project(), 'CvProject')
call TMatch(join(getbufline(cavim#ui#find_buffer('CavimPreview'), 1, '$'), "\n"), '\[design\]\.top ''topp'' is not a module', ':CvProject too')
call cavim#ui#close_preview()

" ---- nothing to check against ----------------------------------------------------------
for [s:name, s:why] in [['nolist', 'no \[design\]\.vcode in lazyverilog\.toml'], ['gone', 'filelist .*/gone/gone\.f is not there'],
      \ ['plain', 'no lazyverilog\.toml with a filelist for this file']]
  execute 'edit' fnameescape(s:dir . '/' . s:name . '/clean.v')
  call TEqual(s:run('Lint'), [], s:name)
  call TMatch(s:said, 'Lint: no violations found in what was checked; .*' . s:why, s:name . ': Lint says why that is little')
endfor
execute 'edit' fnameescape(s:dir . '/nolist/clean.v')
call s:run('Lint')
call TMatch(s:said, 'no \[design\]\.vcode in lazyverilog\.toml: this file is checked by itself', 'Lint checks the file all the same')
call s:run('LintAll')
call TMatch(s:said, 'LintAll: nothing was checked; no \[design\]\.vcode in lazyverilog\.toml\n*$', 'LintAll does not, and does not say it did')
execute 'edit' fnameescape(s:dir . '/gone/clean.v')
call TEqual(s:run('LintAll'), [], 'LintAll without its filelist')
call TFalse(s:said =~# 'no violations found\n*$', 'is not clean')
call TMatch(s:said, 'gone\.f is not there', 'and says why')
CvInfo
call TMatch(join(getbufline(cavim#ui#find_buffer('CavimPreview'), 1, '$'), "\n"), '! filelist .*/gone/gone\.f is not there', ':CvInfo too')
call cavim#ui#close_preview()
call writefile(['../full/clean.v', 'absent1.v', 'absent2.v'], s:dir . '/gone/gone.f')
CvRescan
call TEqual(s:run('LintAll'), [], 'LintAll with files that are not there')
call TMatch(s:said, 'no violations found in what was checked; 2 of 3 files of the filelist are not on disk (:cvproject lists them)', 'how many')
CvInfo
call TMatch(join(getbufline(cavim#ui#find_buffer('CavimPreview'), 1, '$'), "\n"), '! 2 files of the filelist are not on disk', ':CvInfo too')
call cavim#ui#close_preview()
call writefile(['absent1.v', 'absent2.v'], s:dir . '/gone/gone.f')
bwipeout!
execute 'edit' fnameescape(s:dir . '/gone/lazyverilog.toml')
CvRescan
call s:run('LintAll')
call TMatch(s:said, 'LintAll: nothing was checked; 2 of 2 files', 'nothing at all')

" ---- buffers that are no RTL ---------------------------------------------------------------
execute 'edit' fnameescape(s:dir . '/full/top.v')
let s:want = {}
for s:c in ['Lint', 'LintAll']
  let s:want[s:c] = s:run(s:c)
endfor
RtlTree
for s:w in range(1, winnr('$'))
  if getbufvar(winbufnr(s:w), 'cavim_rtltree', 0)
    execute s:w . 'wincmd w'
  endif
endfor
call TTrue(!empty(&buftype), 'in the tree')
for s:c in ['Lint', 'LintAll']
  call TEqual(s:run(s:c), s:want[s:c], s:c . ' in a tree: that of the last RTL window')
  call TMatch(s:said, s:c . ': [2-9] violation(s)', s:c . ' says how many')
endfor
only!
call writefile(['module cell_lib(input a, output y);', '  assign y = a ^ nowhere;', 'endmodule'], s:dir . '/full/cells.txt')
execute 'edit' fnameescape(s:dir . '/full/cells.txt')
for [s:c, s:why] in [['Lint', 'cells.txt is not a Verilog/SystemVerilog buffer'], ['Format', 'this is not an RTL file']]
  call TEqual(s:run(s:c), [], s:c . ' in a text file')
  call TMatch(s:said, s:c . ': ' . s:why, s:c . ' refuses')
endfor
" Vendors name Verilog libraries so.
call rename(s:dir . '/full/cells.txt', s:dir . '/full/cells.vlib')
execute 'edit' fnameescape(s:dir . '/full/cells.vlib')
call TEqual(&filetype, 'verilog', '*.vlib is Verilog')
call TEqual(s:run('Lint'), ['cells.vlib:2:E'], 'and checked')
call TMatch(s:said, 'this file is not in the filelist (:cvprojectadd adds it): checked by itself', 'by itself')
call TDone('test_lint_request')

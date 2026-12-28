" What :Format does with whitespace, with the bundled
" lazyverilog.toml template.  Trailing blanks go, tab indentation becomes
" spaces, tabs inside // and /* */ comments and string literals stay, and a
" range format touches only the selected lines.
execute 'source' fnameescape(expand('<sfile>:p:h') . '/lib.vim')

let s:dir = TCopyFixture('format_whitespace')
call writefile(cavim#toml#text(s:dir), s:dir . '/lazyverilog.toml')
let s:orig = readfile(s:dir . '/ws.sv')
call TTrue(len(filter(copy(s:orig), 'v:val =~# "\\s$"')) >= 4 && len(filter(copy(s:orig), 'v:val =~# "^\\t"')) >= 5,
      \ 'fixture has trailing blanks and tab indentation')

function! s:code(line) abort
  " The line without comments and string literals.
  return substitute(substitute(substitute(a:line, '"\%([^"\\]\|\\.\)*"', '""', 'g'),
        \ '/\*.\{-}\*/', '', 'g'), '//.*', '', '')
endfunction

" ---- whole file --------------------------------------------------------------------
execute 'edit' fnameescape(s:dir . '/ws.sv')
call TTrue(TWaitForServer(), 'server ready')
sleep 300m
call TTrue(cavim#format('full', 1, line('$')) > 0, ':Format changes the file')
let s:now = getline(1, '$')
call TEqual(filter(copy(s:now), 'v:val =~# "\\s$"'), [], 'no trailing blanks left')
call TEqual(filter(copy(s:now), 's:code(v:val) =~# "\\t"'), [], 'no tab left in code')
call TTrue(index(s:now, "// note:\tkeep\ttabs here") >= 0, 'tabs in a // comment kept')
call TTrue(index(s:now, "/* block\tcomment */") >= 0, 'tab in a block comment kept')
call TTrue(!empty(filter(copy(s:now), 'stridx(v:val, "$display(\"a\tb\");") >= 0')), 'tab in a string literal kept')
call TEqual(filter(copy(s:now), 'v:val =~# "^\\s* \\t\\|^\\t"'), [], 'indentation is spaces only')
call TEqual(s:now[1], '    input  logic       clk,', 'port line: trailing blanks removed')
call TEqual(s:now[2], '    input  logic       rst_n,', 'port line: tab indentation becomes 4 spaces')
call TEqual(cavim#format('full', 1, line('$')), 0, 'second :Format changes nothing')
bwipeout!

" ---- a range: only the selected lines change ----------------------------------------
call writefile(s:orig, s:dir . '/ws.sv')
execute 'edit!' fnameescape(s:dir . '/ws.sv')
sleep 300m
let s:ff = index(s:orig, 'always_ff @(posedge clk or negedge rst_n) begin') + 1
let s:end = s:ff + 7
call TEqual(s:orig[s:end - 1], 'end', 'fixture: always_ff block is 8 lines')
call cursor(s:ff, 1)
execute "normal V" . (s:end - s:ff) . "j\<Esc>"
execute "normal gv" . (exists('g:mapleader') ? g:mapleader : '\') . 'f'
let s:now = getline(1, '$')
call TEqual(s:now[: s:ff - 2], s:orig[: s:ff - 2], 'lines above the selection keep their tabs and trailing blanks')
call TEqual(s:now[-3 :], s:orig[-3 :], 'lines below the selection keep their trailing blanks')
let s:block = s:now[s:ff - 1 : s:ff - 1 + (len(s:now) - len(s:orig)) + (s:end - s:ff)]
call TEqual(filter(copy(s:block), 'v:val =~# "\\s$\\|\\t"'), [], 'selected lines: no tabs, no trailing blanks')
call TTrue(index(s:block, "        r_q <= #DLY r_q + 1'b1;") >= 0, 'selected lines re-indented with spaces')
bwipeout!

call TDone('test_format_whitespace')

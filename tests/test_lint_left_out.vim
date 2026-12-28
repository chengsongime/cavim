" What a lint left out because only parameter defaults of modules without an
" instance make it is no gap: said in full once in a session, as a number after
" that, and never in the colour of a warning.
execute 'source' fnameescape(expand('<sfile>:p:h') . '/lib.vim')
call TInTerminal(expand('<sfile>:p'), 40, 130)
set nomore laststatus=2
let s:dir = TCopyFixture('lint_left_out')
call cavim#config_set({'lint_baseline_dir': s:dir . '/.baseline'})

" The last screen line after a:command, and whether it is shown as a warning.
function! s:screen() abort
  return trim(join(map(range(1, &columns), 'screenstring(&lines, v:val)'), ''))
endfunction
function! s:run(command) abort
  messages clear
  execute a:command
  let s:said = execute('messages')
  let s:attr = screenattr(&lines, 3)
  return s:screen()
endfunction
function! s:attr_of(hl) abort
  redraw
  execute 'echohl' a:hl
  echo '[Cavim] x'
  echohl None
  return screenattr(&lines, 3)
endfunction
let s:warning = s:attr_of('WarningMsg')
let s:plain = s:attr_of('None')
call TTrue(s:warning != s:plain, 'a warning can be told by its colour')

execute 'edit' fnameescape(s:dir . '/spare.v')
call TTrue(TWaitForServer(), 'server ready')

call TEqual(s:run('Lint'), '[Cavim] Lint: no violations found; 2 left out, caused only by parameter defaults of unused modules', 'the first time: why')
call TEqual(s:attr, s:plain, 'a clean result is not shown as a warning')
call TEqual(s:run('Lint'), '[Cavim] Lint: no violations found; 2 left out (:messages)', 'after that: how many')
call TEqual(s:attr, s:plain, 'nor is this one')
call TEqual(s:run('LintBaseline'), '[Cavim] LintBaseline: saved with 0 finding(s); :cvlintnew lists what is new since then; 2 left out (:messages)', 'the baseline')
call TEqual(s:attr, s:plain, 'in the plain colour too')

" a result that leaves no room: what to do, complete in :messages
call append(9, map(range(1, 3), '"    wire w_" . v:val . " = nowhere_" . v:val . ";"'))
set columns=90
call TMatch(s:run('LintBaseline'), '^\[Cavim\] LintBaseline: saved with 3 finding(s); :cvlintnew lists', 'a narrow screen: the command to use')
call TMatch(s:said, 'LintBaseline: saved with 3 finding(s) (.*=3); :cvlintnew lists what is new since then; 2 left out', 'all of it in :messages')
set columns=130

" what nobody looked at still warns
call writefile(['used_top.v', 'spare.v', 'not_there.v'], s:dir . '/design.f')
for s:i in range(100)
  let s:line = s:run('LintAll')
  if s:line =~# 'not on disk'
    break
  endif
  sleep 50m
endfor
call TMatch(s:line, 'LintAll: 3 violation(s); 1 of 3 files .* not on disk', 'a file that is not there is said')
call TEqual(s:attr, s:warning, 'as a warning')

" how far the check goes by the design and the filelist is no fault of the code
function! s:clean(command, says) abort
  call TMatch(s:run(a:command), a:says, a:command . ': what it says')
  call TEqual(s:attr, s:plain, a:command . ': not as a warning')
endfunction
let s:dir = TCopyFixture('lint_outside')
execute 'edit' fnameescape(s:dir . '/tb.sv')
call TTrue(TWaitForServer(), 'server ready for the second project')
call s:clean('Lint', 'no violations found; tb (tb\.sv:2) outside of \[design\]\.top')
call s:clean('LintAll', 'no violations found in what was checked; 1 module outside of \[design\]\.top only partly checked$')
call s:clean('LintBaseline', 'LintBaseline: saved with 0 finding(s); .*1 module outside of ')
call s:clean('LintNew', 'LintNew: 0 shown, 0 current\. new=0 .*1 module outside of ')
call writefile(['module apart(input wire i_a, output wire o_b);', '    assign o_b = i_a;', 'endmodule'], s:dir . '/apart.sv')
execute 'edit' fnameescape(s:dir . '/apart.sv')
call s:clean('Lint', 'no violations found; this file is not in the filelist (:cvprojectadd adds it)')

" an instance that is written with a word about its parameters is no fault either
let s:dir = TCopyFixture('generation_pkg')
execute 'edit' fnameescape(s:dir . '/top.sv')
call TTrue(TWaitForServer(), 'server ready for the third project')
call TTrue(cavim#lsp#wait_parsed(bufnr('%'), 20000), 'read')
for s:i in range(100)
  if index(cavim#inst#modules(), 'UART') >= 0
    break
  endif
  sleep 100m
endfor
call cursor(search('^$', 'n'), 1)
call s:clean('Inst UART U_UART', 'Inst UART: .*default kept for ')

call TDone()

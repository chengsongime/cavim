" What :Lint, :LintAll, :LintChanged and :LintBaseline cover:
" complete at once, the whole project and only it.
execute 'source' fnameescape(expand('<sfile>:p:h') . '/lib.vim')
set nomore columns=200 autoread
let s:dir = TCopyFixture('lint_project')
call cavim#config_set({'lint_baseline_dir': s:dir . '/.baseline'})

function! s:git(args) abort
  let l:out = system('cd ' . shellescape(s:dir) . ' && git -c user.name=Test -c user.email=test@example.invalid -c commit.gpgsign=false ' . a:args)
  call TEqual(v:shell_error, 0, 'git ' . a:args . ': ' . l:out)
endfunction
" The findings a:command lists, as FILE:LINE, and what it says.
function! s:run(command) abort
  call setqflist([], ' ', {'title': 'other'})
  messages clear
  execute a:command
  let s:said = execute('messages')
  return map(getqflist(), 'fnamemodify(bufname(v:val.bufnr), ":t") . ":" . v:val.lnum')
endfunction

" ---- complete at once, not when the background compile gets there --------------
execute 'edit' fnameescape(s:dir . '/header/a.sv')
call TTrue(TWaitForServer(), 'server ready')
call TEqual(s:run('LintAll'), ['body.svh:4', 'body.svh:2'], 'LintAll right after opening: findings in the included file')
call TEqual(s:run('Lint'), [], 'Lint: this file has none')
call TMatch(s:said, 'Lint: no violations in this file, 2 in included files (:CvLintAll)', 'Lint does not call it clean')
call append(4, '    assign q_o[0] = 2''b10;')
call TEqual(s:run('Lint'), ['a.sv:5'], 'Lint right after an edit')
call TMatch(s:said, 'Lint: 1 violation(s), 3 in included files (:CvLintAll)', 'both counts')
" The new line also makes two drivers of q_o[0], told at the one in body.svh.
call TEqual(s:run('LintAll'), ['body.svh:2', 'body.svh:4', 'a.sv:5', 'body.svh:2'], 'LintAll right after an edit')
undo
call TEqual(s:run('LintAll'), ['body.svh:4', 'body.svh:2'], 'LintAll right after undo')

" ---- sources beside the toml's directory ----------------------------------------
if executable('git')
  call s:git('init -q')
  call s:git('add beside')
  call s:git('commit -qm initial')
endif
execute 'edit' fnameescape(s:dir . '/beside/rtl/dut.sv')
call writefile(['module tb;', 'endmodule'], s:dir . '/beside/sim/tb.sv')
execute 'edit' fnameescape(s:dir . '/beside/sim/tb.sv')
call TEqual(s:run('LintAll'), ['dut.sv:5'], 'LintAll from sim/: the RTL''s finding')
call TEqual(s:run('LintBaseline'), ['dut.sv:5'], 'LintBaseline agrees')
buffer dut.sv
call TEqual(s:run('Lint'), ['dut.sv:5'], 'Lint in the RTL')
call TEqual(s:run('LintAll'), ['dut.sv:5'], 'LintAll from the RTL')
if executable('git')
  buffer tb.sv
  call TEqual(s:run('LintChanged'), [], 'LintChanged: not changed')
  call writefile(['// changed'] + readfile(s:dir . '/beside/rtl/dut.sv'), s:dir . '/beside/rtl/dut.sv')
  buffer dut.sv
  edit!
  buffer tb.sv
  call TEqual(s:run('LintChanged'), ['dut.sv:6'], 'LintChanged: the RTL was changed')
  call TEqual(s:run('LintChanged lines'), [], 'but not that line')
  buffer dut.sv
  call setline(6, getline(6) . ' // unsaved')
  buffer tb.sv
  call s:run('LintChanged')
  call TMatch(s:said, 'save changes first: .*/beside/rtl/dut.sv', 'unsaved RTL')
endif

" ---- one line per case, this project only ----------------------------------------
execute 'edit' fnameescape(s:dir . '/case/c.sv')
for s:c in ['Lint', 'LintAll', 'LintBaseline']
  call TEqual(s:run(s:c), ['c.sv:7'], s:c . ': one line for the case, nothing of the other projects')
endfor

" ---- a toml that cannot be read ---------------------------------------------------
execute 'edit' fnameescape(s:dir . '/broken/a.sv')
for s:c in ['Lint', 'LintAll', 'LintBaseline']
  call TEqual(s:run(s:c), [], s:c . ' lists nothing')
  call TMatch(s:said, 'lazyverilog\.toml parse error at line 6', s:c . ' names the toml')
  call TFalse(s:said =~# 'no violations', s:c . ' does not call it clean')
endfor
CvInfo
call TMatch(join(getbufline(cavim#ui#find_buffer('CavimPreview'), 1, '$'), "\n"), '! .*line 6', ':CvInfo shows it')

" ---- a listed file that is not there -----------------------------------------------
execute 'edit' fnameescape(s:dir . '/missing/a.sv')
call TEqual(s:run('LintAll'), ['a.sv:5'], 'LintAll goes on without it')
call s:run('LintBaseline')
call TMatch(s:said, 'not on disk: .*missing/gen\.sv (:cvproject lists them)', 'LintBaseline names it')
call TDone('test_project_lint')

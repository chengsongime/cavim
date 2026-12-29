execute 'source' fnameescape(expand('<sfile>:p:h') . '/lib.vim')
set nomore
let s:dir = TCopyFixture('lint_all')
let s:top = s:dir . '/m_top.sv'
let s:orig = readfile(s:top)
call writefile(['"./new block.sv"'], s:dir . '/design.f', 'a')
function! s:git(args) abort
  let l:output = system('cd ' . shellescape(s:dir) . ' && git ' . a:args)
  call TEqual(v:shell_error, 0, 'git ' . a:args . ': ' . l:output)
endfunction
let s:real = executable('git')
if s:real
  call s:git('init -q')
  call s:git('add m_top.sv m_sub.sv design.f lazyverilog.toml')
  call s:git('-c user.name=Test -c user.email=test@example.invalid -c commit.gpgsign=false commit -qm initial')
endif
let s:lines = copy(s:orig)
let s:lines[1] = '    input  logic bad_clock,'
call writefile(s:lines, s:top)
if s:real
  call s:git('add m_top.sv')
endif
call writefile(['module new_block(input logic bad_name);', 'endmodule'], s:dir . '/new block.sv')
execute 'edit' fnameescape(s:top)
call TTrue(TWaitForServer(), 'server')
sleep 600m
let s:path = $PATH
let $PATH = s:dir
LintChanged
let $PATH = s:path
call TMatch(execute('messages'), 'Git required', 'missing Git diagnosed')
call TMatch(execute('messages'), ':cvlintbaseline now and :cvlintnew later', 'and what works without it')
if !s:real
  let $PATH = TTestdata('lint_delta') . ':' . s:path
endif
LintChanged
call TEqual(len(getqflist()), 4, 'three in staged file and one untracked')
call TMatch(getqflist()[0].text, 'implicit net ''i_clk''', 'the name that the renamed port leaves behind, also without background_compilation')
call TMatch(getqflist()[2].text, 'files/naming.*address', 'unchanged line included in file view')
LintChanged lines naming
call TEqual(len(getqflist()), 2, 'changed lines only')
call TEqual(map(getqflist(), 'v:val.lnum'), [2,1], 'staged hunk and new file')
call TMatch(getqflist()[1].text, 'bad_name', 'space in path')
LintReport
call TEqual(len(getqflist()), 5, 'full snapshot includes unchanged file')
call setline(3, '    input  logic bad_addr,')
LintChanged lines
call TMatch(execute('messages'), 'save changes first', 'avoid stale disk line numbers')
call TEqual(len(getqflist()), 5, 'blocked keeps full report')
if s:real
  write
  sleep 350m
  LintChanged lines
  call TEqual(map(getqflist(), 'v:val.lnum'), [2,3,1], 'staged and unstaged adjacent lines')
  call s:git('add m_top.sv "new block.sv"')
  call s:git('-c user.name=Test -c user.email=test@example.invalid -c commit.gpgsign=false commit -qm next')
  " With csh as the login shell, as at many EDA sites.
  let s:csh = filter(['/bin/tcsh', '/bin/csh'], 'executable(v:val)')
  if empty(s:csh)
    call TNote('csh SKIPPED (no csh)')
  else
    call writefile(['module new_block(input logic bad_name2);', 'endmodule'], s:dir . '/new block.sv')
    let s:saved = [&shell, &shellredir, &shellpipe]
    let [&shell, &shellredir, &shellpipe] = [s:csh[0], '>&', '|& tee']
    LintChanged lines naming
    let [&shell, &shellredir, &shellpipe] = s:saved
    call TEqual(map(getqflist(), 'v:val.lnum'), [1], 'csh: the changed line')
    call s:git('checkout -q -- "new block.sv"')
  endif
  LintChanged
  call TEqual(getqflist(), [], 'clean tree')
  LintReport
  call TEqual(len(getqflist()), 5, 'clean filter keeps full report')
endif
let $PATH = s:path
call TDone('test_lint_git')

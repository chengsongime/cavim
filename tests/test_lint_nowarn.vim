" The lists say the code of the compiler's warnings, and [lint].nowarn in
" lazyverilog.toml takes it.
execute 'source' fnameescape(expand('<sfile>:p:h') . '/lib.vim')
set nomore columns=200
let s:dir = TCopyFixture('lint_nowarn')
let s:toml = s:dir . '/lazyverilog.toml'
call cavim#config_set({'lint_baseline_dir': s:dir . '/.baseline'})

function! s:run(command) abort
  call setqflist([], ' ', {'title': 'other'})
  messages clear
  execute a:command
  let s:said = execute('messages')
  return map(getqflist(), 'v:val.lnum . v:val.type . " " . v:val.text')
endfunction

execute 'edit' fnameescape(s:dir . '/m_top.sv')
call TTrue(TWaitForServer(), 'server ready')
let s:error = '7E use of undeclared identifier ''other_clk'''
let s:module = '6W unknown module ''m_gone'''
let s:width = '5W implicit conversion truncates from 8 to 4 bits'
let s:style = '2W [style] trailing whitespace'
for s:c in ['Lint', 'LintAll']
  call TEqual(s:run(s:c), [s:error, s:width . ' [width-trunc]', s:module . ' [UnknownModule]', s:style],
        \ s:c . ': the codes of the warnings')
endfor

" ---- a baseline has the texts without it, as those saved before -----------------
call s:run('LintBaseline')
call TEqual(filter(getqflist(), 'v:val.lnum == 5')[0].text,
      \ '[baseline/width] implicit conversion truncates from 8 to 4 bits [width-trunc]', 'LintBaseline shows it')
let s:saved = join(readfile(glob(s:dir . '/.baseline/*.json')))
call TTrue(stridx(s:saved, 'truncates from 8 to 4 bits') > 0, 'the finding is saved')
call TEqual(stridx(s:saved, 'width-trunc'), -1, 'without the code')
call s:run('LintNew all')
call TMatch(s:said, 'new=0 existing=4 resolved=0', 'and compared without it')

" ---- left out ---------------------------------------------------------------------
" The lines with a mark of a finding, when they are a:lines.
function! s:published(lines) abort
  for l:i in range(200)
    let l:signs = uniq(sort(map(copy(sign_getplaced(bufnr('m_top.sv'), {'group': 'LSPDiag'})[0].signs), 'v:val.lnum'), 'n'))
    if l:signs == a:lines | break | endif
    sleep 50m
  endfor
  return l:signs
endfunction
call TEqual(s:published([2]), [2], 'the text shows the rule')
execute 'split' fnameescape(s:toml)
call append(search('^\[lint\]$'), 'nowarn = ["width-trunc"]')
write
wincmd p
for s:c in ['Lint', 'LintAll']
  call TEqual(s:run(s:c), [s:error, s:module . ' [UnknownModule]', s:style], s:c . ': left out')
endfor
execute 'buffer' fnameescape(s:toml)
%substitute/"width-trunc"/"width-trunc", "UnknownModule", "UndeclaredIdentifier", "lint-style"/
write
buffer m_top.sv
call TEqual(s:run('LintAll'), [], 'errors and rules too')
call TEqual(s:published([]), [], 'nor shown in the text')

" ---- a name that is none -----------------------------------------------------------
let g:cavim_last_notify = ''
execute 'buffer' fnameescape(s:toml)
%substitute/"width-trunc"/"width-trnc"/
write
buffer m_top.sv
for s:i in range(200)
  if !empty(g:cavim_last_notify) | break | endif
  sleep 50m
endfor
call TMatch(g:cavim_last_notify, '\[lint\]\.nowarn: unknown code "width-trnc"', 'by name')
call TEqual(s:run('LintAll'), [s:width . ' [width-trunc]'], 'and the others apply')
call TDone('test_lint_nowarn')

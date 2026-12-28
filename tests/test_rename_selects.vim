" Rename of a struct field that is used behind any number of selects, next to a
" signal, and to a type of another module, of the same name; a use nobody can
" tell is shown with the question, before anything is changed.
execute 'source' fnameescape(expand('<sfile>:p:h') . '/lib.vim')
set nomore hidden
let s:dir = TCopyFixture('rename_selects')
let s:all = ['types_pkg.sv', 'A.sv', 'B.sv', 'C.sv', 'TOP.sv']
function! s:text(name) abort
  return join(readfile(s:dir . '/' . a:name), "\n")
endfunction
function! s:texts() abort
  return map(copy(s:all), 's:text(v:val)')
endfunction
" Rename the name at the end of the pattern with these answers; the messages.
function! s:rename(file, pattern, to, answers) abort
  execute 'edit' fnameescape(s:dir . '/' . a:file)
  call TTrue(TWaitForServer(), 'server ready ' . a:file)
  call cursor(1, 1)
  call TTrue(search(a:pattern) > 0, 'found ' . a:pattern)
  messages clear
  let g:cavim_last_confirm = ''
  let g:cavim_last_confirm_preview = 0
  let g:cavim.test_confirms = copy(a:answers)
  let l:out = execute('LspRename ' . a:to) . execute('messages')
  call TEqual(g:cavim.test_confirms, [], 'every answer was asked for')
  silent wall
  return l:out
endfunction
function! s:preview() abort
  let l:b = bufnr('CavimPreview')
  return l:b > 0 ? getbufline(l:b, 1, '$') : []
endfunction
if !executable('/opt/slang/slang')
  call TNote('compile checks SKIPPED (no slang)')
endif
function! s:compiles(what) abort
  if executable('/opt/slang/slang')
    let l:out = system('cd ' . shellescape(s:dir) . ' && /opt/slang/slang -f design.f --top TOP 2>&1')
    call TEqual(v:shell_error, 0, a:what . ' compiles: ' . l:out)
  endif
endfunction
let s:before = s:texts()
call s:compiles('the fixture')
let s:question = '1 place may use the old name and stays as it is; rename anyway?'
let s:place = '  ' . s:dir . '/C.sv:8: assign q = k[1][0].mm;'

" --- refused by the user: the place was shown, nothing is changed ------------------
let s:windows = winnr('$')
call TMatch(s:rename('types_pkg.sv', 'logic v; logic \zsmm', 'mask', [0]), 'cancelled, nothing was changed', 'field: cancelled')
call TEqual(g:cavim_last_confirm, s:question, 'field: the question')
call TFalse(empty(g:cavim_last_confirm_preview), 'field: asked with the list open')
call TEqual(s:preview()[:2], ['Nothing is renamed yet. The old name stays at these places (manual update needed):', '', s:place],
      \ 'field: the places, before the rename')
call TEqual(s:texts(), s:before, 'field: cancel changes nothing')
call TEqual([winnr('$'), expand('%:t'), expand('<cword>')], [s:windows, 'types_pkg.sv', 'mm'], 'field: back at the name, the list is closed')

" --- a signal of the name of the field --------------------------------------------
call s:rename('A.sv', '^    logic  *\zsmm;', 'bare', [])
call TEqual(s:text('A.sv'), substitute(substitute(substitute(s:before[1], 'logic           \zsmm', 'bare', ''),
      \ 'assign \zsmm', 'bare', ''), '= \zsmm;', 'bare;', ''), 'signal: no field changes')
call TEqual(s:texts()[2:], s:before[2:], 'signal: no other file changes')
call s:compiles('signal')
let s:a = s:text('A.sv')

" --- the field ----------------------------------------------------------------------
call TMatch(s:rename('A.sv', 'mix\[2\]\[i.*\.\zsmm', 'mask', [1]), '1 unresolved rename location', 'field: what is left is said after it, too')
call TEqual(g:cavim_last_confirm, s:question, 'field: the same question from a use')
call TEqual(s:preview()[2:], [s:place], 'field: the list after the rename')
call TEqual(s:text('types_pkg.sv'), substitute(s:before[0], 'mm', 'mask', ''), 'field: the declaration')
call TEqual(s:text('A.sv'), substitute(s:a, '\.mm', '.mask', 'g'), 'field: every use, nothing else')
call TEqual(s:texts()[2:], s:before[2:], 'field: the type of another module stays')
" The place that was named is the only one to change by hand.
call writefile(split(substitute(s:text('C.sv'), '\.mm', '.mask', ''), "\n"), s:dir . '/C.sv')
call s:compiles('field')

" --- the type of another module -----------------------------------------------------
let s:b = s:text('B.sv')
let s:others = [s:text('types_pkg.sv'), s:text('A.sv'), s:text('TOP.sv')]
call s:rename('B.sv', 'x\[0\]\[1\]\.\zsmm', 'own', [])
call TEqual(s:text('B.sv'), substitute(substitute(s:b, '\.mm', '.own', 'g'), 'logic v; logic \zsmm', 'own', ''), 'own type: its field')
call TEqual([s:text('types_pkg.sv'), s:text('A.sv'), s:text('TOP.sv')], s:others, 'own type: nothing else')
call s:compiles('own type')
call TDone('test_rename_selects')

" What is wrong in a lazyverilog.toml is marked on its own line, not on line 1 where the
" server puts all of it, each with its own text.
execute 'source' fnameescape(expand('<sfile>:p:h') . '/lib.vim')
set nomore columns=160
let s:dir = resolve(TCopyFixture('rtltree'))
let s:toml = s:dir . '/lazyverilog.toml'
execute 'edit' fnameescape(s:dir . '/m_top.sv')
call TTrue(TWaitForServer(), 'server ready')

" [line, first column, end, text] of each mark, when there are a:n of them.
function! s:marks(n) abort
  let l:marks = []
  for l:i in range(200)
    let l:marks = map(copy(lsp#diag#GetDiagsForBuf(bufnr(s:toml))),
          \ '[v:val.range.start.line + 1, v:val.range.start.character, v:val.range.end.character, v:val.message]')
    if len(l:marks) == a:n && l:marks !=# s:before
      break
    endif
    sleep 50m
  endfor
  let s:before = l:marks
  return sort(l:marks)
endfunction
let s:before = v:null
function! s:save(lines) abort
  call deletebufline('%', 1, '$')
  call setline(1, a:lines)
  write
endfunction

execute 'edit' fnameescape(s:toml)
let s:good = getline(1, '$')
let s:n = len(s:good)
call s:save(s:good + ['', '[lint.statement]', 'regisfalse = true'])
call TEqual(s:marks(1), [[s:n + 3, 0, 10, '[lint.statement].regisfalse: unknown key, ignored']], 'one: on its line')
call TEqual(map(sign_getplaced(bufnr('%'), {'group': '*'})[0].signs, 'v:val.lnum'), [s:n + 3], 'and its sign')

" several, one of a kind that has no line
call s:save(s:good + ['', '[format]', 'indnt_size = 2', 'indent_size = "x"', '', '[wrong]', 'a = 1'])
let s:marks = s:marks(3)
call TEqual(s:marks[1 :], [[s:n + 3, 0, 10, '[format].indnt_size: unknown key, ignored'], [s:n + 6, 0, 7, '[wrong]: unknown section, ignored']],
      \ 'each on its line')
call TEqual(s:marks[0][0], 1, 'without a line: on the first')
call TMatch(s:marks[0][3], '^lazyverilog\.toml value error(s):\n  \[format\]\.indent_size: expected [^\n]*$', 'and only that')

" a line that cannot be read had its place before
call s:save(s:good + ['', 'x = '])
let s:marks = s:marks(1)
call TEqual(s:marks[0][0], s:n + 2, 'a syntax error')

call s:save(s:good)
call TEqual(s:marks(0), [], 'corrected: nothing is left')
call TDone('test_toml_marks')

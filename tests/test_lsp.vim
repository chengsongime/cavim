" Unit tests for the pure helpers in autoload/cavim/lsp.vim.
execute 'source' fnameescape(expand('<sfile>:p:h') . '/lib.vim')

let g:cavim_test_stub = 1

" --- UTF-16 column conversion ------------------------------------------------
call TEqual(cavim#lsp#utf16_to_byte('abc', 2), 2, 'utf16 ascii col')
call TEqual(cavim#lsp#utf16_to_byte('αβγ x', 2), 4, 'utf16 greek 2-byte chars')
call TEqual(cavim#lsp#utf16_to_byte('a😀b', 1), 1, 'utf16 emoji start')
call TEqual(cavim#lsp#utf16_to_byte('a😀b', 3), 5, 'utf16 emoji end (2 units)')
call TEqual(cavim#lsp#byte_to_utf16('a😀b', 5), 3, 'byte to utf16 emoji')
call TEqual(cavim#lsp#utf16_to_byte('abc', 99), 3, 'utf16 clamps past end')

" --- URI round trip ----------------------------------------------------------
let s:f = '/tmp/a b/c#d.sv'
let s:uri = cavim#lsp#uri_from_fname(s:f)
call TEqual(s:uri, 'file:///tmp/a%20b/c%23d.sv', 'uri encodes space and hash')
call TEqual(cavim#lsp#fname_from_uri(s:uri), s:f, 'uri round trip')

" --- Text edits --------------------------------------------------------------
function! s:Edit(sl, sc, el, ec, text) abort
  return {'range': {'start': {'line': a:sl, 'character': a:sc},
        \ 'end': {'line': a:el, 'character': a:ec}}, 'newText': a:text}
endfunction

call TEqual(cavim#lsp#apply_text_edits_to_lines(['foo bar'],
      \ [s:Edit(0, 0, 0, 3, 'baz')]), ['baz bar'], 'single line replace')

call TEqual(cavim#lsp#apply_text_edits_to_lines(['a', 'b', 'c'],
      \ [s:Edit(0, 0, 3, 0, "x\ny\n")]), ['x', 'y'], 'whole doc replace with trailing newline')

call TEqual(cavim#lsp#apply_text_edits_to_lines(['a', 'b'],
      \ [s:Edit(1, 1, 1, 1, "\nc")]), ['a', 'b', 'c'], 'insert newline at end of line')

call TEqual(cavim#lsp#apply_text_edits_to_lines(['a😀b'],
      \ [s:Edit(0, 1, 0, 3, 'X')]), ['aXb'], 'emoji replaced by utf16 columns')

call TEqual(cavim#lsp#apply_text_edits_to_lines(['a', 'b'], [], 1), ['a', 'b'], 'no edits')

" eol=0: the document has no trailing newline; inserting "x\n" keeps two lines
call TEqual(cavim#lsp#apply_text_edits_to_lines(['a'],
      \ [s:Edit(0, 0, 0, 0, "x\n")], 0), ['x', 'a'], 'eol=0 insertion')

" two edits on the same line, applied bottom-up
call TEqual(cavim#lsp#apply_text_edits_to_lines(['a-b-c'],
      \ [s:Edit(0, 4, 0, 5, 'C'), s:Edit(0, 0, 0, 1, 'A')]), ['A-b-C'], 'two same-line edits')

" multi-line edit keeping surrounding text
call TEqual(cavim#lsp#apply_text_edits_to_lines(['head', 'old1', 'old2', 'tail'],
      \ [s:Edit(1, 0, 3, 0, "new1\nnew2\n")]), ['head', 'new1', 'new2', 'tail'], 'multi-line replace')

" edits at one place keep the order of the array (LSP), an insertion in front
" of the replacement that starts there included
call TEqual(cavim#lsp#apply_text_edits_to_lines(['ab'],
      \ [s:Edit(0, 1, 0, 1, '1'), s:Edit(0, 1, 0, 1, '2')]), ['a12b'], 'two insertions at one place')
call TEqual(cavim#lsp#apply_text_edits_to_lines(['abc'],
      \ [s:Edit(0, 1, 0, 1, "x\n"), s:Edit(0, 1, 0, 2, 'B')]), ['ax', 'Bc'],
      \ 'an insertion and a replacement at one place')
" (Connect sends the declaration of a wire after the instances that use it)
call TEqual(cavim#lsp#apply_text_edits_to_lines(['m u ();', 'n v ();'],
      \ [s:Edit(0, 0, 1, 0, "m u (w);\n"), s:Edit(1, 0, 2, 0, "n v (w);\n"),
      \  s:Edit(0, 0, 0, 0, "wire a;\n"), s:Edit(0, 0, 0, 0, "wire w;\n")]),
      \ ['wire a;', 'wire w;', 'm u (w);', 'n v (w);'],
      \ 'insertions listed after the replacement at their place come before it')
call TEqual(cavim#lsp#apply_text_edits_to_lines(['a', 'b'],
      \ [s:Edit(9, 0, 9, 0, 'c')]), ['a', 'b', 'c'], 'a position after the end')
call TEqual(cavim#lsp#apply_text_edits_to_lines(['a', 'b'],
      \ [s:Edit(0, 0, 2, 0, '')]), [''], 'everything deleted')
call TEqual(cavim#lsp#apply_text_edits_to_lines(['a', 'b'],
      \ [s:Edit(0, 1, 1, 0, '')], 0), ['ab'], 'eol=0, two lines joined')

" Random edits, against the obvious way: on the text, last edit first.
function! s:Naive(lines, edits, eol) abort
  let l:text = join(a:lines, "\n") . (a:eol ? "\n" : '')
  let l:start = [0]
  for l:line in a:lines
    call add(l:start, l:start[-1] + strlen(l:line) + 1)
  endfor
  for l:e in reverse(copy(a:edits))
    let l:s = l:start[l:e.range.start.line] + l:e.range.start.character
    let l:t = l:start[l:e.range.end.line] + l:e.range.end.character
    let l:text = strpart(l:text, 0, l:s) . l:e.newText . strpart(l:text, l:t)
  endfor
  return split(substitute(l:text, "\n$", '', ''), "\n", 1)
endfunction
let s:seed = srand(20261221)
function! s:Rand(n) abort
  return rand(s:seed) % a:n
endfunction
let s:bad = []
let s:rounds = 0
new
for s:round in range(300)
  let s:lines = map(range(1 + s:Rand(8)), 'repeat(nr2char(97 + s:Rand(6)), s:Rand(5))')
  let s:edits = []
  let [s:l, s:c] = [0, 0]
  while s:l < len(s:lines) && s:Rand(4)
    " start after the end of the edit before, end a little further on
    let s:l1 = s:l + s:Rand(2)
    if s:l1 >= len(s:lines) | break | endif
    let s:c1 = (s:l1 == s:l ? s:c : 0)
    let s:c1 += s:Rand(strlen(s:lines[s:l1]) - s:c1 + 1)
    let s:l2 = min([s:l1 + s:Rand(3), len(s:lines) - 1])
    let s:c2 = s:l2 == s:l1 ? s:c1 : 0
    let s:c2 += s:Rand(strlen(s:lines[s:l2]) - s:c2 + 1)
    call add(s:edits, s:Edit(s:l1, s:c1, s:l2, s:c2,
          \ ['', 'X', "Y\n", "\nZ", "P\nQ\nR"][s:Rand(5)]))
    let [s:l, s:c] = [s:l2, s:c2 + 1]
    if s:c > strlen(s:lines[s:l]) | let [s:l, s:c] = [s:l + 1, 0] | endif
  endwhile
  let s:eol = s:Rand(2)
  let s:want = s:Naive(s:lines, s:edits, s:eol)
  " the order of the array does not matter to edits at different places
  let s:got = cavim#lsp#apply_text_edits_to_lines(s:lines, reverse(copy(s:edits)), s:eol)
  silent %delete _
  call setline(1, s:lines)
  call cavim#lsp#replace_changed_lines(bufnr(''), s:lines, s:want)
  if s:got !=# s:want || getline(1, '$') !=# s:want
    call add(s:bad, [s:lines, s:edits, s:eol, s:want, s:got, getline(1, '$')])
  endif
  let s:rounds += !empty(s:edits)
endfor
call TEqual(s:bad[:0], [], 'random edits')
call TTrue(s:rounds > 150, 'random edits: ' . s:rounds . ' rounds with edits')

" Only the lines that differ are written: marks on the others stay, also with
" lines added and removed above them.
silent %delete _
call setline(1, ['a', 'b', 'c', 'd', "nul\nnul", 'f'])
call setpos("'a", [0, 4, 1, 0])
call setpos("'b", [0, 6, 1, 0])
call TEqual(cavim#lsp#replace_changed_lines(bufnr(''), getline(1, '$'),
      \ ['new', 'a', 'B', 'c', 'd', 'nul', 'f']), 1, 'lines replaced')
call TEqual(getline(1, '$'), ['new', 'a', 'B', 'c', 'd', 'nul', 'f'], 'lines replaced: text')
call TEqual([line("'a"), line("'b")], [5, 7], 'marks stay on their lines')
set nomodified
call TEqual(cavim#lsp#replace_changed_lines(bufnr(''), getline(1, '$'), getline(1, '$')), 0, 'no difference')
call TEqual(&modified, 0, 'no difference: not modified')
bwipeout!

call TDone('test_lsp')

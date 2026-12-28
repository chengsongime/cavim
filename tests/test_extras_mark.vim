" vim-mark with our key layout and patches (scripts/extras/patches/vim-mark,
" vim-ingo-library) on the trimmed ingo-library.
execute 'source' fnameescape(expand('<sfile>:p:h') . '/lib.vim')

function! s:marks() abort
  return map(filter(getmatches(), 'v:val.group =~# "^MarkWord"'), '[v:val.group, v:val.pattern]')
endfunction

let s:dir = TCopyFixture('extras')
execute 'edit' s:dir . '/align.sv'

" Key layout.
call TEqual(maparg('<Leader>m', 'n'), '<Plug>MarkSet', '<Leader>m marks (normal)')
call TEqual(maparg('<Leader>m', 'x'), '<Plug>MarkSet', '<Leader>m marks (visual)')
call TEqual(maparg('<Leader>R', 'n'), '<Plug>MarkRegex', 'MarkRegex on <Leader>R')
call TEqual(maparg('<Leader>r', 'n'), '', '<Leader>r left free for <Leader>rn/rt/rw')
call TEqual(maparg('<Leader>gm', 'n'), '', '<Leader>gm left free for <Leader>g')
call TEqual(maparg('<Leader>n', 'n'), '<Plug>MarkClear', '<Leader>n clears')
call TEqual(maparg('*', 'n'), '<Plug>MarkSearchNext', '* jumps between marks')

" Mark two signals with different colours, jump, clear.
call cursor(search('cnt <='), 1)
call feedkeys("\\m", 'xt')
call cursor(search('flag_q'), 1)
call feedkeys("\\m", 'xt')
call TEqual(s:marks(), [['MarkWord1', '\<cnt\>'], ['MarkWord2', '\<flag_q\>']],
      \ 'two identifiers marked in two colours')
call TFalse(empty(execute('highlight MarkWord2')->matchstr('guibg=\S\+\|ctermbg=\S\+')),
      \ 'MarkWord2 has a colour')
call cursor(search('cnt <='), 1)
call feedkeys('*', 'xt')
call TEqual(getline('.'), '    cnt <= cnt + 1; // count', '* jumps to the next occurrence of the mark')
" <Leader>R prompts with input(), which a headless Vim cannot answer; the
" mapping is checked above and its regex path (Normalize, then mark) below.

" Patch ingo 0001: very-magic counts were mangled into \{2\,3\} (E554).
let v:errmsg = ''
Mark /\v<[a-z]{2,4}_in>/
call TEqual(v:errmsg, '', ':Mark /\v..{2,4}/ accepted')
call TEqual(s:marks()[-1], ['MarkWord3', '\<[a-z]\{2,4\}_in\>'], 'very-magic count converted to magic')
call TTrue(search(s:marks()[-1][1], 'nw') > 0, 'very-magic count pattern finds text')

" Patch mark 0001: stray ':' broke this <Plug> mapping (E488).
let v:errmsg = ''
execute "normal \<Plug>MarkSearchUsedGroupPrev"
call TFalse(v:errmsg =~# 'E488', '<Plug>MarkSearchUsedGroupPrev works')

" Patch mark 0002: an unusable palette must not wipe the colours.
let v:errmsg = ''
silent! MarkPalette bogus
call TMatch(v:errmsg, 'palette not available here: bogus', 'unknown palette reported')
colorscheme default
call TFalse(execute('highlight MarkWord1') =~# 'cleared', 'colours survive a ColorScheme event')
call feedkeys("\\n", 'xt')
MarkClear
call TEqual(s:marks(), [], 'all marks cleared')
bwipeout!

" A user who already maps <Leader>n and * keeps them, without E227 (the
" upstream defaults use <unique>).
let s:out = tempname()
call system(printf('%s -Nu %s -i NONE -es --cmd %s -c %s -c "qa!" </dev/null',
      \ shellescape(v:progpath), shellescape(g:cv_root . '/tests/minimal.vim'),
      \ shellescape('nnoremap <Leader>n :noh<CR>|nnoremap * *N'),
      \ shellescape('call writefile([maparg("<Leader>n","n"), maparg("*","n"), maparg("<Leader>m","n"), execute("messages")], "' . s:out . '")')))
let s:r = readfile(s:out)
call TEqual(s:r[0:2], [':noh<CR>', '*N', '<Plug>MarkSet'], "user's mappings kept, others added")
call TFalse(join(s:r) =~# 'E227', 'no E227 at startup')

call TDone('test_extras_mark')

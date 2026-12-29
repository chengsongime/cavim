" A file that is changed in many places while the quickfix lists are long: the
" entries keep their lines, and the Vim of the bundle (scripts/el7/vim-patches)
" goes through the lists once, not once for every place.
execute 'source' fnameescape(expand('<sfile>:p:h') . '/lib.vim')
let s:dir = tempname()
call mkdir(s:dir)
call writefile(map(range(1, 4000), '"line " . v:val'), s:dir . '/long.sv')
execute 'noautocmd edit' s:dir . '/long.sv'
let s:b = bufnr('%')
let s:other = bufadd('other.sv')
" Every 100th entry is in this file: lines 1, 101, 201, ...
for s:i in range(2)
  call setqflist([], ' ', {'items': map(range(0, 199999), '{"bufnr": v:val % 100 ? s:other : s:b, "lnum": v:val % 4000 + 1, "text": "line " . (v:val % 4000 + 1)}')})
endfor
" Texts of the entries here, against the lines they lead to.
function! s:lost() abort
  let l:here = filter(getqflist(), 'v:val.bufnr == s:b && v:val.text =~# "^line"')
  return [len(l:here), len(filter(l:here, 'getline(v:val.lnum) !=# v:val.text'))]
endfunction
call TEqual(s:lost(), [2000, 0], 'the entries before')

let s:t = reltime()
call append(0, 'new')
let s:one = reltimefloat(reltime(s:t))
let s:t = reltime()
for s:i in range(1, 500) | call append(s:i * 7, 'new') | endfor
let s:many = reltimefloat(reltime(s:t))
call TEqual(s:lost(), [2000, 0], 'lines added: the entries go along')
call setqflist([{'bufnr': s:b, 'lnum': 1, 'text': 'new'}], 'a')
call append(0, 'first')
call TEqual([getqflist()[-1].lnum, s:lost()], [2, [2000, 0]], 'an entry added in between goes along too')
undo
call TEqual(getqflist()[-1].lnum, 1, 'and back')
undo
call TEqual(s:lost()[1], 0, 'undo: back again')
colder
call TEqual(s:lost(), [2000, 0], 'the older list as well')
call setqflist([], 'r', {'items': [{'bufnr': s:b, 'lnum': 5, 'text': getline(5)}]})
call append(0, 'new')
call TEqual(s:lost(), [1, 0], 'a list with other entries')
call setqflist([], 'f')
call append(0, 'new')
call TEqual(getqflist(), [], 'no list any more')

if execute('version') =~# 'Modified by Cavim'
  call TTrue(s:many < s:one * 50 + 0.05, printf('500 places: %.0f ms, one: %.1f ms', s:many * 1000, s:one * 1000))
else
  call TNote('not the Vim of the bundle: ' . printf('500 places: %.0f ms, one: %.1f ms', s:many * 1000, s:one * 1000))
endif
call TDone('test_qf_marks')

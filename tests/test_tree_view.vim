" RtlTree folds one node's subtree, the window is wide enough
" for its rows (within the screen), and paths are shown relative to the
" project root whatever the current directory; jumps still land right.
execute 'source' fnameescape(expand('<sfile>:p:h') . '/lib.vim')

let s:dir = TCopyFixture('tree_view')
execute 'edit' fnameescape(s:dir . '/top.sv')
call TTrue(TWaitForServer(), 'server ready')
sleep 600m
set columns=200

call cavim#tree#open(0, 1)
let s:tb = cavim#ui#find_buffer('CavimRtlTree')
let s:tw = cavim#ui#window_for_buffer(s:tb)
call win_gotoid(s:tw)
let s:t = getline(1, '$')
call TEqual(len(s:t), 9, 'header 3 + 6 nodes: ' . string(s:t))
function! s:lnum(pat) abort
  return index(getline(1, '$'), a:pat) + 1
endfunction
let s:core = match(s:t, '^├─ core ') + 1
let s:leaf_a = match(s:t, '(u_a)') + 1
let s:leaf_b = match(s:t, '(u_b)') + 1
let s:uart = match(s:t, '^└─ uart_tx ') + 1
let s:uleaf = match(s:t, '(u_l)') + 1
call TTrue(s:core > 0 && s:uart > 0 && s:uleaf > 0, 'rows found')

" --- paths relative to the project root; same-named files apart ----------
call TMatch(s:t[s:core - 1], '\[core/core\.sv\]$', 'core: project-relative path')
call TMatch(s:t[s:leaf_a - 1], '\[core/leaf\.sv\]$', 'core/leaf.sv')
call TMatch(s:t[s:uleaf - 1], '\[uart tx/leaf\.sv\]$', 'uart tx/leaf.sv: same name, other dir, with a space')
call TEqual(cavim#tree#display_path('/opt/ip/x.sv', 'project'), '/opt/ip/x.sv', 'outside the project: full path')
call TEqual(cavim#tree#display_path(expand('~') . '/ip/x.sv', 'project'), '~/ip/x.sv', 'outside the project under $HOME: ~/...')
call TEqual(cavim#tree#path_mode(), 'project', 'default path mode is project')

" --- wide enough for every row --------------------------------------------
let s:widest = max(map(getline(4, '$'), 'strdisplaywidth(v:val)'))
call TTrue(winwidth(0) >= s:widest, 'width ' . winwidth(0) . ' shows the widest tree row (' . s:widest . ')')
call TTrue(&l:winfixwidth, 'width kept when other windows open')
let s:old = &columns
let &columns = 80
call TEqual(cavim#tree#width(getline(1, '$')), 40, '80 columns: half the screen')
let &columns = 60
call TEqual(cavim#tree#width(getline(1, '$')), 30, '60 columns: half the screen')
let &columns = 120
call TEqual(cavim#tree#width(map(range(3), 'repeat("x", 100)')), 60, '120 columns, 100-wide rows: half the screen')
let &columns = s:old
call TEqual(cavim#tree#width(['x']), 3, 'narrow tree: as narrow as its rows')

" --- zc on core folds only core's subtree ---------------------------------
call cursor(s:core, 1)
normal! zc
call TEqual(foldclosed(s:core), s:core, 'core row starts the closed fold')
call TEqual(foldclosed(s:leaf_a), s:core, 'core_leaf u_a hidden')
call TEqual(foldclosed(s:leaf_b), s:core, 'core_leaf u_b hidden')
call TEqual(foldclosed(s:uart), -1, 'sibling uart_tx still visible')
call TEqual(foldclosed(s:uleaf), -1, "uart_tx's child still visible")
call TEqual(foldclosed(4), -1, 'root still visible')
call TMatch(foldtextresult(s:core), '^├─ core .*\[core/core\.sv\]  (+2)$', 'closed row keeps its text')
call cursor(s:uleaf, 1)
normal! zc
call TEqual(foldclosed(s:uleaf), s:uart, "zc on a leaf folds its parent's subtree")
call TEqual(foldclosed(s:core), s:core, 'core fold unchanged')
normal! zR
call cursor(s:core, 1)
call cavim#tree#jump('')
call TEqual(expand('%:p'), resolve(s:dir . '/core/core.sv'), 'after unfolding, jump from core lands in core.sv')

" --- after :cd the same text and the right files ----------------------------
cd /
call cavim#tree#refresh()
call win_gotoid(cavim#ui#window_for_buffer(s:tb))
call TEqual(getline(s:uleaf), s:t[s:uleaf - 1], 'after :cd / the rows read the same')
call cursor(s:uleaf, 1)
call cavim#tree#jump('')
call TEqual(expand('%:p'), resolve(s:dir . '/uart tx/leaf.sv'), 'jump into the dir with a space')
call TEqual(getline(1), 'module uart_leaf(', 'the right leaf.sv')
call win_gotoid(cavim#ui#window_for_buffer(s:tb))
call cursor(s:leaf_a, 1)
call cavim#tree#jump('')
call TEqual(getline(1), 'module core_leaf(', 'the other leaf.sv')

" o (split) opens from the source window, not inside the narrow tree
let s:tw = cavim#ui#window_for_buffer(s:tb)
let s:tww = winwidth(win_id2win(s:tw))
let s:nwin = winnr('$')
call win_gotoid(s:tw)
call cursor(s:uart, 1)
call cavim#tree#jump('split')
call TEqual(expand('%:t'), 'uart_tx.sv', 'o: opened uart_tx.sv')
call TEqual(winnr('$'), s:nwin + 1, 'o: one more window')
call TEqual(winwidth(win_id2win(s:tw)), s:tww, 'o: tree width unchanged')
call TTrue(winwidth(0) > s:tww, 'o: the split is in the wide source column')

" a buffer with unsaved changes (nohidden): jumping to the same file does
" not reload it (E37), to another file opens a split instead of failing
set nohidden
call win_gotoid(s:tw)
call cursor(s:leaf_a, 1)
call cavim#tree#jump('')
call append(0, '// unsaved')
let s:nwin = winnr('$')
call win_gotoid(s:tw)
call cursor(s:leaf_b, 1)
let v:errmsg = ''
call cavim#tree#jump('')
call TEqual([v:errmsg, expand('%:t'), getline(1)], ['', 'leaf.sv', '// unsaved'], 'same modified file: kept, no E37')
call win_gotoid(s:tw)
call cursor(s:uart, 1)
call cavim#tree#jump('')
call TEqual([v:errmsg, expand('%:t'), winnr('$')], ['', 'uart_tx.sv', s:nwin + 1], 'other file from a modified buffer: opened in a split')
call TTrue(getbufvar(bufnr('core/leaf.sv'), '&modified'), 'the unsaved changes are still there')

call TDone('test_tree_view')

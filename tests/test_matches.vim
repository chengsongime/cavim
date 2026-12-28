" Highlights of our scratch buffers (tables, tree, lists, previews) are
" window matches.  They must stay with their buffer: a window that switches
" to source code loses only our matches (the user's own stay), and they come
" back when the scratch buffer is shown again.
execute 'source' fnameescape(expand('<sfile>:p:h') . '/lib.vim')

" Our match groups in window a:win, and all its matches.
function! s:ours(win) abort
  return filter(map(getmatches(a:win), 'v:val.group'),
        \ 'v:val =~# "^Cavim" || v:val ==# "CursorLine"')
endfunction
function! s:all(win) abort
  return map(getmatches(a:win), 'v:val.group')
endfunction

let s:dir = TCopyFixture('interface')
execute 'edit' s:dir . '/m_top.sv'
let s:src = bufnr('%')
let s:srcwin = win_getid()
call matchadd('Todo', 'u_src')
let s:user = s:all(s:srcwin)
call TEqual(s:user, ['Todo'], 'user highlight in the source window')
call TTrue(TWaitForServer(), 'server ready')
sleep 400m

" ---- helper level: new, reuse, show again -----------------------------------------
call cavim#ui#define_highlights()
let s:sb = cavim#ui#scratch_buffer('CavimTestList')
call setbufline(s:sb, 1, ['title', 'row'])
execute 'botright sbuffer' s:sb
let s:lw = win_getid()
call cavim#ui#clear_matches(s:lw)
call cavim#ui#match_line(s:lw, 1, 'CavimPreviewTitle')
call cavim#ui#match_pos(s:lw, 'CavimKeyGuide', [[2, 1, 3]])
call TEqual(s:ours(s:lw), ['CavimPreviewTitle', 'CavimKeyGuide'], 'list: highlights added')
call TEqual(s:all(s:srcwin), s:user, 'list: source window untouched')
execute 'buffer' s:src
call TEqual(s:all(s:lw), [], 'list window reused for source: our highlights gone')
execute 'buffer' s:sb
call TEqual(s:ours(s:lw), ['CavimPreviewTitle', 'CavimKeyGuide'], 'list shown again: highlights back')
call cavim#ui#clear_matches(s:lw)
call cavim#ui#match_line(s:lw, 1, 'CavimPreviewTitle')
call TEqual(s:ours(s:lw), ['CavimPreviewTitle'], 're-render replaces, not adds')
execute 'buffer' s:src
execute 'buffer' s:sb
call TEqual(s:ours(s:lw), ['CavimPreviewTitle'], 'shown again after re-render: only the new set')
close

" ---- :Interface pair table, then single table -------------------------------------
call win_gotoid(s:srcwin)
call cavim#interface#open('u_src', 'u_dst')
let s:ib = cavim#ui#find_buffer('CavimInterface')
let s:iw = cavim#ui#window_for_buffer(s:ib)
call TTrue(len(s:ours(s:iw)) > 0, 'interface: table highlighted')
call TEqual(s:all(s:srcwin), s:user, 'interface: source window keeps only the user highlight')
call win_gotoid(s:iw)
execute 'buffer' s:src
call TEqual(s:ours(s:iw), [], 'interface window switched to source: no table colours')
call win_gotoid(s:srcwin)
call cavim#interface#single('u_src')
let s:ib2 = cavim#ui#find_buffer('CavimSingleInterface')
let s:iw2 = cavim#ui#window_for_buffer(s:ib2)
call TTrue(len(s:ours(s:iw2)) > 0, 'single table highlighted')
call win_gotoid(s:iw2)
execute 'buffer' s:src
call TEqual(s:ours(s:iw2), [], 'single table window switched to source: no table colours')
call TEqual(s:all(s:srcwin), s:user, 'after both tables: source window unchanged')
call win_gotoid(s:srcwin)
only

" ---- RtlTree ------------------------------------------------------------------------
call cavim#tree#open(0, 1)
let s:tb = cavim#ui#find_buffer('CavimRtlTree')
let s:tw = cavim#ui#window_for_buffer(s:tb)
call TTrue(len(s:ours(s:tw)) > 0, 'tree highlighted')
call win_gotoid(s:tw)
execute 'buffer' s:src
call TEqual(s:ours(s:tw), [], 'tree window switched to source: no tree colours')
execute 'buffer' s:tb
call TTrue(index(s:ours(s:tw), 'CavimRtlTreeTitle') >= 0, 'tree shown again: title colour back')
call TEqual(s:all(s:srcwin), s:user, 'after the tree: source window unchanged')

call TDone('test_matches')

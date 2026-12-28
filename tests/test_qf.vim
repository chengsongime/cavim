" Exercise the actual buffer mappings, including reuse by other lists.
execute 'source' fnameescape(expand('<sfile>:p:h') . '/lib.vim')
set nomore hidden
" Reuse an existing hidden location list while a plugin report is active.
call setloclist(0, [{'text':'prior'}])
set eventignore+=BufNew
lopen
lclose
set eventignore-=BufNew
let s:dir = TCopyFixture('eda_proj')
let s:src = s:dir . '/rtl/m_leaf.sv'
let s:log = s:dir . '/report.log'
call writefile(['Error-[IND] Identifier not declared', 'm_leaf.sv, 5', '  complete original', '',
      \ 'Warning-[WIDTH] Truncated', 'm_top.sv, 5', '',
      \ 'Warning-[IND] Missing', 'missing.sv, 1', '',
      \ 'Warning-[IND] Stale', 'm_leaf.sv, 99'], s:log)
call cavim#config_set({'eda': {'log_base': s:dir . '/rtl', 'detail_popup': 0}, 'qf_context': 1})
execute 'edit' fnameescape(s:src)
call setline(5, '    // unsaved edit')
execute 'VcsLog' fnameescape(s:log)
copen
function! s:peek() abort
  normal p
  let l:ids = filter(popup_list(), 'popup_getoptions(v:val).title =~# " / "')
  call TEqual(len(l:ids), 1, 'single preview')
  return empty(l:ids) ? '' : join(getbufline(winbufnr(l:ids[0]), 1, '$'), "\n")
endfunction
let s:win = win_getid()
let s:id = getqflist({'id':0}).id
let s:text = s:peek()
call TEqual(win_getid(), s:win, 'focus retained')
call TMatch(s:text, 'unsaved buffer / run version unknown', 'external log')
call TMatch(s:text, '> \+5 \+// unsaved edit', 'unsaved line')
call TFalse(s:text =~# 'input  logic', 'limited context')
call TMatch(s:text, "Error-\\[IND\\].*m_leaf.sv, 5\n  complete original", 'raw block')
normal p
call TFalse(cavim#qf#visible(), 'toggle off')
call cursor(3, 1)
call TMatch(s:peek(), 'Source unavailable: .*missing.sv', 'missing path')
execute "normal \<CR>"
call TEqual(win_getid(), s:win, 'no blank file opened')
call cavim#qf#close()
call cursor(4, 1)
call TMatch(s:peek(), 'outside current source', 'stale line')
call cavim#qf#close()
call cursor(2, 1)
call TMatch(s:peek(), 'i_unused', 'unloaded source')
execute "normal \<CR>"
call TEqual([expand('%:t'), line('.')], ['m_top.sv', 5], 'real jump')
copen
let g:cavim.test_selects = [-1, 2, 1]
normal f
call TEqual(len(getqflist()), 4, 'cancel')
normal f
call TEqual(g:cavim_last_select, ['All', 'IND (3)', 'WIDTH (1)'], 'categories')
call TEqual(len(getqflist()), 1, 'category')
normal e
call TEqual(len(getqflist()), 0, 'empty intersection')
normal F
call TEqual(len(getqflist()), 4, 'recover original')
let g:cavim.test_selects = [1, 2]
normal f
normal e
call TEqual(map(getqflist(), 'v:val.lnum'), [1, 99], 'combined filters')
call TEqual(getqflist({'id':0}).id, s:id, 'same list')
call s:peek()
execute 'SpyGlassReport' fnameescape(TTestdata('eda_logs/moresimple.rpt'))
copen
call TFalse(cavim#qf#visible(), 'no stale popup')
call cursor(index(map(getqflist(), 'v:val.text =~# "W240"'), 1) + 1, 1)
call TMatch(s:peek(), '\[3\] \+W240 \+Warning', 'raw SpyGlass row')
let g:cavim.test_selects = [1]
normal s
call TEqual(getqflist({'id':0}).id, s:id, 'VCS history')
call TEqual(len(getqflist()), 2, 'report retains filters')
normal F
call TEqual(getqflist()[0].user_data.cv_detail[-1], '  complete original', 'raw survives')
silent cnewer
call setqflist([], ' ', {'title': 'outside', 'items': [{'text':'other'}]})
call TEqual(maparg('p','n'), '', 'unrelated list')
let g:cavim.test_selects = [0]
CvQf
call TMatch(getqflist({'title':0}).title, 'SpyGlass', 'command selects source')
call cavim#lint#set_list('Cavim Lint', [{'filename':s:src,'lnum':5,'text':'[naming] name','type':'I'}])
copen
let g:cavim.test_selects = [1]
normal f
let s:lint = getqflist({'id':0}).id
call TMatch(s:peek(), '\[naming\] name', 'lint original')
call cavim#lint#set_list('Cavim Lint', [{'text':'[other] fresh','type':'W'}])
call TEqual(getqflist({'id':0}).id, s:lint, 'rerun replaces filtered lint')
call TEqual(getqflist()[0].text, '[other] fresh', 'fresh report')
call TMatch(s:peek(), 'No source location', 'no location')
" A list as high as the screen leaves no room above it: the preview is over the half
" without the cursor, and shows the reported line and the message.
execute 'VcsLog' fnameescape(s:log)
let s:old_lines = &lines
set lines=40
copen
wincmd _
for s:row in [1, 2]
  call cursor(s:row, 1)
  call TMatch(s:peek(), '\n> *\d\+ ', 'the reported line is marked')
  let s:pop = filter(popup_list(), 'popup_getoptions(v:val).title =~# " / "')[0]
  let s:pos = popup_getpos(s:pop)
  let s:said = getbufline(winbufnr(s:pop), 1, '$')
  call TTrue(s:pos.core_height > index(s:said, 'Original message') + 1, 'room for the message: ' . s:pos.core_height)
  let s:at = win_screenpos(0)[0] + winline() - 1
  call TTrue(s:at < s:pos.line || s:at >= s:pos.line + s:pos.height, 'the row stays in sight: ' . s:at . ' ' . string(s:pos))
  call cavim#qf#close()
endfor
let &lines = s:old_lines
cclose
call TFalse(cavim#qf#visible(), 'close cleans up')
call setloclist(0, [{'text':'local'}])
set eventignore+=BufNew
lopen
set eventignore-=BufNew
call TEqual(maparg('p','n'), '', 'leave location lists alone')
lclose
call TFalse(join(readfile(s:src)) =~# 'unsaved edit', 'disk untouched')
call TDone('test_qf')

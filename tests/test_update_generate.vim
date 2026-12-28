execute 'source' fnameescape(expand('<sfile>:p:h') . '/lib.vim')
set nomore hidden
let s:d = TCopyFixture('impact')
let s:top = s:d . '/top.sv'
let s:fifo = s:d . '/fifo.sv'
let s:original = readfile(s:top)
let s:disk = readfile(s:fifo)
execute 'edit' fnameescape(s:fifo)
call TTrue(TWaitForServer(), 'server ready')
sleep 750m
CvImpact! FIFO
call setline(3, '    parameter int ID = 0')
call setline(7, '    input logic flush,')
let s:edit = getline(1,'$')
CvImpact FIFO
call TEqual(getloclist(0,{'context':1}).context.total,32,'all active copies')
" A generate loop is one place of the text: the preview says how many paths and
" which (its pages, key p), and there is no second question for them.
let s:seen = ''
for s:page in range(1, 6)
  call cavim#config_set({'test_selects':[4,0],'test_confirms':repeat([5], s:page) + [0]})
  CvUpdate
  call TEqual(g:cavim.test_confirms,[],'the preview was asked about')
  let s:seen .= join(g:cavim_last_confirm_preview,"\n") . "\n"
endfor
call TMatch(s:seen,'1 sites, 30 shared paths, 1 files','their number')
call TMatch(s:seen,'shared: TOP.bank\[31\].U_FIFO','additional paths listed')
call TEqual(readfile(s:top),s:original,'no confirmation no changes')
call cavim#config_set({'test_selects':[1,0],'test_confirms':[1]})
CvUpdate
let s:out = join(readfile(s:top),"\n")
call TEqual(count(s:out,'.flush()'),2,'32 paths map to two written statements')
call TEqual(count(s:out,'/* CV stale: .wr_ready('),2,'two physical stale ports')
call TMatch(s:out,'/\* CV stale: \.TAG(i) \*/','generate override')
call TMatch(s:out,'\.WIDTH(i+8)','parameter expression stays intact')
call TMatch(s:out,'FIFO U_DEAD ();','inactive generate excluded')
call TEqual(getline(1,'$'),s:edit,'child changes remain unsaved')
call TEqual(readfile(s:fifo),s:disk,'child disk unchanged')
call cavim#config_set({'test_selects':[1,0],'test_confirms':[1]})
CvUpdate FIFO
call TEqual(g:cavim.test_selects,[1,0],'idempotent even with a pinned baseline')
call TEqual(join(readfile(s:top),"\n"),s:out,'no duplicate edits')
ConnectUndo
call TEqual(readfile(s:top),s:original,'restore all 32 paths')
call TDone('test_update_generate')

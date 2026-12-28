" After :CvUpdate the message says how many instances were updated, and that
" the module itself is not saved; the list compares with the file on disk then.
execute 'source' fnameescape(expand('<sfile>:p:h') . '/lib.vim')
set nomore hidden
let s:d = TCopyFixture('update_macro')
execute 'edit' fnameescape(s:d . '/unit.sv')
call TTrue(TWaitForServer(), 'server ready')
call search('flush_i')
call append(line('.'), '    input  wire stop_i,')
function! s:run(selects, confirms) abort
  call cavim#config_set({'test_selects': a:selects, 'test_confirms': a:confirms})
  messages clear
  CvUpdate UNIT
  return split(execute('messages'), "\n")[-1]
endfunction
let s:last = s:run([1, 0], [1])
call TMatch(s:last, '^\[Cavim\] CvUpdate UNIT: 3 instance(s) updated\. unit\.sv is not saved yet\. 1 instance(s) not updated, connected by position', 'unsaved module')
call TMatch(getloclist(0, {'title': 1}).title, '^CvImpact UNIT \[disk\] \d/5 instances affected$', 'the list keeps its title')
silent write
call append(search('stop_i'), '    input  wire go_i,')
silent write
let s:last = s:run([1, 0], [1])
call TMatch(s:last, '^\[Cavim\] CvUpdate UNIT: 3 instance(s) updated\. CvImpact UNIT ', 'saved module')
" The other files of the edit that are not saved are in the same message; :CvUndo
" names the command once, with the answers below the files.
call append(search('go_i'), '    input  wire halt_i,')
silent write
execute 'split' fnameescape(s:d . '/top.sv')
wincmd p
let s:last = s:run([1, 0], [1])
let s:n = len(g:cavim_last_apply.unsaved)
call TTrue(s:n > 0, 'files left unsaved')
call TMatch(s:last, '^\[Cavim\] CvUpdate UNIT: 3 instance(s) updated\. ' . s:n . ' other files\= not saved, :wall\. CvImpact UNIT ', 'unsaved files')
call TFalse(execute('messages') =~# 'Changed, not saved', 'no message of its own')
let g:cavim.test_confirms = [2]
CvUndo
call TMatch(g:cavim_last_confirm, '^Undo CvUpdate UNIT in \d file(s)?\n', 'question')
call TDone('test_update_message')

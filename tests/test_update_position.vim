" :CvUpdate leaves instances connected by position alone.  A port in the middle
" of the list shifts their connections, and only one of hundreds of lines in the
" location list said so: the preview and the last message do as well.
execute 'source' fnameescape(expand('<sfile>:p:h') . '/lib.vim')
set nomore hidden
let s:d = TCopyFixture('update_position')
execute 'edit' fnameescape(s:d . '/fifo.sv')
call TTrue(TWaitForServer(), 'server ready')
call search('clk,')
call append(line('.'), '    input  logic       rst_n,')
call cavim#config_set({'test_selects': [1, 0], 'test_confirms': [1]})
messages clear
CvUpdate FIFO
let s:text = '4 instance(s) not updated, connected by position (a port that is not the last one shifts their connections): \S*side\.sv:7, \S*side\.sv:8'
let s:preview = join(get(g:, 'cavim_last_confirm_preview', []), "\n")
call TMatch(s:preview, 'note: ' . s:text, 'the preview')
call TMatch(split(execute('messages'), "\n")[-1], '^\[Cavim\] CvUpdate FIFO: 1 instance(s) updated\. fifo\.sv is not saved.*\. ' . s:text, 'the last message')
execute 'edit' fnameescape(s:d . '/side.sv')
call TMatch(join(getline(1, '$'), "\n"), 'u_pos0 (clk, a, b);', 'left alone')
call TDone('test_update_position')

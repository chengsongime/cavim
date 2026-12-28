" On one line of a terminal of 130 columns stands what to do: messages that were
" cut start with it, and long paths are paths in the project; the rest is in
" :messages.
execute 'source' fnameescape(expand('<sfile>:p:h') . '/lib.vim')
call TInTerminal(expand('<sfile>:p'), 40, 130)
set nomore hidden laststatus=2

function! s:screen() abort
  return trim(join(map(range(1, &columns), 'screenstring(&lines, v:val)'), ''))
endfunction
" What a:command shows; g:whole is what :messages has.
function! s:run(command) abort
  messages clear
  redraw!
  execute a:command
  let g:whole = split(execute('messages'), "\n")[-1]
  let g:attr = screenattr(&lines, 3)
  return s:screen()
endfunction
execute 'echohl WarningMsg'
echo '[Cavim] x'
echohl None
let s:warning = screenattr(&lines, 3)

" --- paths ---------------------------------------------------------------------
let s:dir = TCopyFixture('connect_keep')
let s:log = s:dir . '/.cache/lazyverilog/eda/vcs/runs/20261227-103140-339-3/stdout.log'
call TTrue(len(s:log) > 130, 'a path longer than the screen')
call TEqual(s:run('call cavim#ui#notify("VCS runs in the background, log " . s:log)'),
      \ '[Cavim] VCS runs in the background, log .cache/lazyverilog/eda/vcs/runs/20261227-103140-339-3/stdout.log', 'a file of the project')
call TEqual(s:run('call cavim#ui#error("read-only file " . fnamemodify(s:dir, ":~") . "/rtl/top.sv:12: and more, " . s:log[:-5] . ".txt")'),
      \ '[Cavim] read-only file rtl/top.sv:12: and more, .cache/lazyverilog/eda/vcs/runs/20261227-103140-339-3/stdout.txt', 'two of them, one with ~ and a line')
call TMatch(g:whole, 'read-only file \~\?/.*/rtl/top\.sv:12: .* /.*stdout\.txt$', ':messages has them as they were')
execute 'cd' fnameescape(s:dir . '/.cache/..')
call TEqual(s:run('call cavim#ui#warn("log " . s:dir . "/a.log")'), '[Cavim] log ' . (len(s:dir) + 18 <= v:echospace ? s:dir . '/' : '') . 'a.log', 'one that fits stays')
cd -
let s:simv = 'simulate: :!cd ' . s:dir . '/sim && ../a/simv'
set columns=250
call TEqual(s:run('call cavim#ui#notify("log " . s:log . " " . s:simv)'), '[Cavim] log .cache/' . matchstr(s:log, 'lazyverilog/.*') . ' ' . s:simv, 'a :! command is as typed')
set columns=130
call TEqual(s:run('call cavim#ui#warn("a / b, and/or c " . repeat("x", 130))')[:24], '[Cavim] a / b, and/or c x', 'a slash alone is no path')

" --- connections -------------------------------------------------------------------
call TMatch(s:run('CvUndo'), 'CvUndo: nothing to undo; u undoes the last change of this file', 'what to do instead')
call cavim#config_set({'test_confirms': [1, 1, 1, 1], 'test_selects': [], 'test_inputs': []})
execute 'edit' fnameescape(s:dir . '/top.sv')
call TTrue(TWaitForServer(), 'server ready')
call cavim#lsp#execute('lazyverilog.connectInfo', [cavim#lsp#buffer_uri()])
Connect top.u_core.u_fifo.o_full top.u_uart.i_hold
set columns=70
call TEqual(s:run('CvUndo'), '[Cavim] CvUndo: undid u_core.u_fifo.o_full -> u_uart.i_h…', 'the names of the route before what they have in common')
call TMatch(g:whole, 'undid top\.u_core\.u_fifo\.o_full -> top\.u_uart\.i_hold$', 'all of it in :messages')
set columns=130

" --- :CvUpdate ------------------------------------------------------------------------
let s:d = TCopyFixture('update_position')
execute 'edit' fnameescape(s:d . '/fifo.sv')
call search('clk,')
call append(line('.'), '    input  logic       rst_n,')
call cavim#config_set({'test_selects': [1, 0], 'test_confirms': [1]})
call TMatch(s:run('CvUpdate FIFO'), '^\[Cavim\] CvUpdate FIFO: 1 instance(s) updated\. 4 instance(s) not updated, connected by position: side\.sv:7, side\.sv:8$', 'where a hand is needed')
call TMatch(g:whole, 'CvUpdate FIFO: 1 instance(s) updated\. fifo\.sv is not saved yet\. 4 instance(s) not updated', ':messages has the counts and what is not saved')

" --- the colour of a result --------------------------------------------------------------
let s:vcs = s:d . '/vcs.log'
call writefile(['Warning-[TFIPC] Too few instance port connections', 'top.sv, 7', '"FIFO u0(.a(a));"', '  The above instance has fewer port connections.', ''], s:vcs)
call TMatch(s:run('VcsLog ' . fnameescape(s:vcs)), 'VCS: 0 error(s), 1 warning(s)', 'a run with a warning')
call TTrue(g:attr != s:warning, 'is no failure')

" --- the simulation (last: its project starts the server) ------------------------------
" The command that starts a simulation is on the line to its end.
let s:project = TCopyFixture('eda_tops')
call writefile(insert(readfile(s:project . '/lazyverilog.toml'), 'run_dir = "sim"', 2) + ['[eda]', 'top = "tb_chip"'], s:project . '/lazyverilog.toml')
call writefile(['#!/bin/sh', 'for a in "$@"; do [ "$prev" = "-l" ] && log="$a"; [ "$prev" = "-o" ] && out="$a"; prev="$a"; done', 'touch "$log" "$out"'], s:project . '/vcs.sh')
call setfperm(s:project . '/vcs.sh', 'rwxr-xr-x')
call cavim#config_set({'eda': {'vcs': s:project . '/vcs.sh', 'open_quickfix': 0}})
execute 'edit' fnameescape(s:project . '/rtl/chip.sv')
execute 'cd' fnameescape(s:project . '/rtl')
call TEqual(s:run('call cavim#eda#vcs("-top tb_unit_of_the_cache") | call cavim#eda#wait("VCS", 20000)'),
      \ '[Cavim] VCS: 0 error(s); top tb_unit_of_the_cache; simulate: :!cd ../sim && ../.cache/lazyverilog/eda/vcs/simv', 'whole')
call TEqual(g:cavim_last_notify, 'VCS: 0 error(s), 0 warning(s), 0 info; top tb_unit_of_the_cache; simulate: :!cd ../sim && ../.cache/lazyverilog/eda/vcs/simv', 'the message itself has all counts')
cd -

call TDone()

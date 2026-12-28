execute 'source' fnameescape(expand('<sfile>:p:h') . '/lib.vim')
set nomore hidden
let s:dir = tempname()
call mkdir(s:dir, 'p')
let s:lines = ['module big(input wire clk);']
for s:i in range(1000)
  call extend(s:lines, ['logic q' . s:i . ';', 'always_ff @(posedge clk) begin',
        \ '    if (clk) begin', '        q' . s:i . ' <= 1;', '    end', 'end', ''])
endfor
call writefile(s:lines + ['endmodule'], s:dir . '/big.sv')
execute 'edit' fnameescape(s:dir . '/big.sv')
call TTrue(TWaitForServer(), 'server ready')
call TTrue(cavim#lsp#wait_parsed(bufnr('%')), 'parsed')
call TTrue(cavim#fold#refresh(bufnr('%')) >= 2000, 'nested folding ranges')
let s:n = 3 + 7*800
101foldclose
execute s:n . 'foldclose'
call TEqual(foldclosed(s:n), s:n, 'closed block')
call append(3500, ['// editing big file', '// shift remaining folds'])
call cavim#fold#schedule(bufnr('%'))
call TTrue(cavim#fold#refresh(bufnr('%')) >= 2000, 'refresh after unsaved insert')
call TEqual(foldclosed(s:n+2),s:n+2,'closed block moved with edit')
call TEqual(foldclosed(101),101,'fold above edit preserved')
call TEqual(foldlevel(s:n+4),3,'nested fold still present')
call TEqual(len(b:cavim_fold_levels),line('$')+1,'level for every line')
call TEqual(b:cavim_fold_tick,b:changedtick,'fold levels current')
" Pending edits must be delivered before foldingRange, even if a timer
" flushes Vim's listeners while the synchronous RPC is waiting.
let s:events = []
let s:listener = listener_add({b,start,end,added,changes -> add(s:events, 'change')})
call deletebufline(bufnr('%'),3501,3502)
function! s:flush(timer) abort
  call add(s:events, 'timer')
  call listener_flush()
endfunction
let s:timer = timer_start(0, function('s:flush'))
call TTrue(cavim#fold#refresh(bufnr('%')) >= 2000, 'refresh after deletion')
call TEqual(foldclosed(s:n),s:n,'closed fold after deletion')
call TEqual(foldclosed(101),101,'earlier fold after deletion')
call timer_stop(s:timer)
call listener_remove(s:listener)
call TEqual(get(s:events, 0, ''), 'change', 'edit delivered before the RPC yields to timers')
call TTrue(&modified,'edit not written')
call TDone('test_fold_large')

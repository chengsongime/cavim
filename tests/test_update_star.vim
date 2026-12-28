" CvUpdate and `.*`: a signal with the name of the new port is
" connected already, otherwise the port is written beside the `.*`; one that is
" gone is taken out where it is named.
execute 'source' fnameescape(expand('<sfile>:p:h') . '/lib.vim')
set nomore hidden
let s:d = TCopyFixture('update_star')
let s:chip = s:d . '/chip.sv'
execute 'edit' fnameescape(s:d . '/unit.sv')
call TTrue(TWaitForServer(), 'server ready')
call cavim#lsp#wait_parsed(bufnr('%'), 10000)
function! s:update(selects, confirms) abort
  messages clear
  let g:cavim_last_confirm_preview = []
  call cavim#config_set({'test_selects': a:selects, 'test_confirms': a:confirms})
  CvUpdate unit
  return execute('messages')
endfunction

let s:said = s:update([1, 0], [1, 1])
let s:preview = join(g:cavim_last_confirm_preview, "\n")
call TMatch(s:said, '5 instance(s) updated', 'all that lack a port')
call TTrue(s:said !~# 'by hand', 'none left to the user')
call TMatch(s:preview, 'note: no edit for 1 instance(s): \.\* connects the signals with the names of the ports', 'connected by name')
call TMatch(s:preview, 'chip.u_a.u_lacks  (has \.\*: written beside it)', 'the preview says so')
call TEqual(filter(copy(readfile(s:chip)), 'v:val =~# "u_lacks\\|u_has\\|u_first\\|u_spare"'),
      \ ['    unit u_lacks (.*, .flush(), .state());', '    unit u_has (.*);',
      \ '    unit u_first (.q(), .*, .flush(), .state());', '    unit u_spare (.*, .state());'], 'what is written')
let s:lines = join(readfile(s:chip), "\n")
call TMatch(s:lines, '\n        \.\*,\n        \.q    (out),\n        \.flush (),\n        \.state ()\n        /\* CV stale: \.scan (clk) \*/', 'beside what is gone')
call TMatch(s:update([1, 0], []), 'no automatic changes for unit: its \d instance(s) have all ports, by \.\* where it is written', 'and that is all')

" The design has no error about unit left.
execute 'edit' fnameescape(s:chip)
call cavim#lsp#wait_parsed(bufnr('%'), 10000)
Lint
call cavim#qf#finish()
call TEqual(map(filter(getqflist(), 'v:val.type ==# "E"'), 'v:val.text'), [], 'no error is left')
call TDone('test_update_star')

" Code actions asked for right after an edit, before the
" server has parsed it, are not silently missing: the client waits for the
" parse (or retries once).
execute 'source' fnameescape(expand('<sfile>:p:h') . '/lib.vim')

let s:dir = TCopyFixture('codeaction')
execute 'edit' s:dir . '/m_top.sv'
call TTrue(TWaitForServer(), 'server ready')
sleep 400m

function! s:offered(lnum) abort
  let g:cavim.test_selects = []
  unlet! g:cavim_last_select
  messages clear
  call cavim#codeaction#open(a:lnum, a:lnum)
  return get(g:, 'cavim_last_select', [])
endfunction

" Type a new instance and ask at once, several times in a row (each edit is
" new to the server).
for s:i in range(1, 5)
  let s:at = search('^endmodule', 'n')
  call append(s:at - 1, printf('    m_leaf u_new%d ();', s:i))
  let s:titles = s:offered(s:at)
  call TTrue(index(s:titles, 'AutoInst: expand m_leaf') >= 0,
        \ 'edit ' . s:i . ': AutoInst offered on the line just typed (' . string(s:titles) . ')')
  call TTrue(execute('messages') !~# 'no actions available', 'edit ' . s:i . ': not reported as none')
endfor

" The server's diagnostics have no version: those for the text before pass for the ones
" of the text just typed.  The block still gets the clock and the reset of the module,
" at the indent of the project, though the server is not through with a long file.
let s:long = ['module m_long (', '    input wire clk_i,', '    input wire rst_ni,', '    output logic [31:0] sum_o', ');']
for s:i in range(6000)
  call add(s:long, printf('    logic [31:0] sig_%d; assign sig_%d = 32''d%d + {16''h0, sum_o[15:0]};', s:i, s:i, s:i))
endfor
call writefile(s:long + ['endmodule'], s:dir . '/m_long.sv')
execute 'edit' s:dir . '/m_long.sv'
call TTrue(cavim#lsp#wait_parsed(bufnr('%'), 20000), 'the long file is read')
for s:i in range(1, 3)
  call append(line('$') - 1, map(range(48), 'printf("    logic typed_%d_%d;", s:i, v:val)'))
  call cavim#lsp#sync_buffer(bufnr('%'))
  " What a late notification for the text before does.
  let b:LspDiagsVersion = cavim#lsp#server().syncedBuffers[bufnr('%')].version
  let s:at = line('$')
  call cursor(s:at, 1)
  let g:cavim.test_selects = ['Insert always_ff block']
  call cavim#codeaction#open(s:at, s:at)
  call TEqual(getline(s:at), '  always_ff @(posedge clk_i or negedge rst_ni) begin', 'typed ' . s:i . ': the names and the indent of the module')
endfor

" On a name that is not declared, for which AutoWire is there: only the menu, no word of
" a rename that nobody asked for.
call append(line('$') - 1, '  assign not_declared = clk_i;')
let s:at = line('$') - 1
call cursor(s:at, 10)
messages clear
let g:cavim.test_selects = [-1]
call cavim#codeaction#open(s:at, s:at)
call TFalse(execute('messages') =~# 'renam', 'an undeclared name: nothing about a rename: ' . execute('messages'))

call TDone('test_codeaction_fresh')

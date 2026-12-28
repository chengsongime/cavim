" Changes reach the server as the changed lines only (patch lsp/0006), and the
" server then has exactly the text of the buffer: random edits of every kind,
" each compared with what the notifications add up to, and the server itself
" asked now and then.
execute 'source' fnameescape(expand('<sfile>:p:h') . '/lib.vim')

let s:dir = tempname()
call mkdir(s:dir, 'p')
let s:body = ['module sync_t(input wire clk);']
for s:i in range(150)
  call extend(s:body, ['  logic [7:0] q' . s:i . ';', '  always_ff @(posedge clk) begin',
        \ '    q' . s:i . ' <= 8''d1; // 中文 é', '  end'])
endfor
call writefile(s:body + ['endmodule'], s:dir . '/sync_t.sv')
execute 'edit' fnameescape(s:dir . '/sync_t.sv')
call TTrue(TWaitForServer(), 'server ready')
let s:fn = cavim#lsp#functions()

" What the server has, from the notifications.
let s:model = join(getline(1, '$'), "\n") . "\n"
let s:sent = 0
let s:whole = 0
let s:versions = []
let s:Send = s:fn.sendNotification
function! s:offset(pos) abort
  return (a:pos.line ? matchend(s:model, "\n", 0, a:pos.line) : 0) + a:pos.character
endfunction
function! s:spy(method, params) abort
  call s:Send(a:method, a:params)
  if a:method ==# 'textDocument/didChange'
    let s:sent += 1
    call add(s:versions, a:params.textDocument.version)
    for l:c in a:params.contentChanges
      if has_key(l:c, 'range')
        let l:from = s:offset(l:c.range.start)
        let l:to = s:offset(l:c.range.end)
        let s:model = strpart(s:model, 0, l:from) . l:c.text . strpart(s:model, l:to)
        let s:last = strlen(l:c.text)
      else
        let s:whole += 1
        let s:model = l:c.text
        let s:last = strlen(l:c.text)
      endif
    endfor
  endif
endfunction
let s:fn.sendNotification = function('s:spy')

function! s:text() abort
  return join(getline(1, '$'), "\n") . (&eol ? "\n" : '')
endfunction

" The server's own copy: the view is empty unless its text is the same.
function! s:server_agrees() abort
  let l:start = reltime()
  while reltimefloat(reltime(l:start)) < 20
    let l:r = cavim#lsp#execute('lazyverilog.preprocessorView', [cavim#lsp#buffer_uri(), 1, s:text()])
    if l:r.ok && type(l:r.result) == v:t_dict && has_key(l:r.result, 'branches')
      return 1
    endif
    sleep 20m
  endwhile
  call TNote(string(l:r)[: 200])
  return 0
endfunction
call TTrue(s:server_agrees(), 'same text after opening')

" Any message takes the pending changes along; this one the server ignores.
function! s:send() abort
  call s:fn.sendNotification('$/cancelRequest', {'id': 0})
endfunction


" One typed character is one line, not 20 kB.
call cursor(300, 1)
execute 'normal! ix'
call s:send()
call TEqual([s:sent, s:whole, s:last], [1, 0, strlen(getline(300)) + 1], 'one key sends its line')
call TEqual(s:model, s:text(), 'the line went to the right place')
call s:send()
call cavim#lsp#sync_buffer(bufnr('%'))
call TEqual(s:sent, 1, 'nothing is sent twice')

" Without a request the change goes out by itself, once for many changes.
let s:sent = 0
let s:t = reltime()
execute "normal! 200@='ix\<C-v>\<Esc>j'\<CR>"
global/logic/normal! Ains
while !s:sent && reltimefloat(reltime(s:t)) < 20
  sleep 5m
endwhile
sleep 30m
call TEqual([s:sent, s:whole], [1, 0], 'hundreds of changes at once are one notification')
call TEqual(s:model, s:text(), 'and all of them are in it')

" Random edits.  The seed is fixed: a failure can be repeated.
let s:seed = srand(20261221)
function! s:rnd(n) abort
  return rand(s:seed) % a:n
endfunction
let s:ops = [
      \ {-> execute("normal! i" . repeat('y', 1 + s:rnd(3)))},
      \ {-> execute("normal! A // t")},
      \ {-> execute("normal! ol1\<CR>l2\<CR>l3")},
      \ {-> execute("normal! Oabove")},
      \ {-> execute("normal! i\<CR>")},
      \ {-> execute("normal! i\<BS>\<BS>\<BS>")},
      \ {-> execute("normal! i\<C-u>\<BS>x")},
      \ {-> execute('silent! normal! ' . (1 + s:rnd(6)) . 'dd')},
      \ {-> execute('silent! normal! ' . (1 + s:rnd(4)) . 'yyjp')},
      \ {-> execute('silent! normal! ddP')},
      \ {-> execute('silent! normal! J')},
      \ {-> execute('silent! normal! 3J')},
      \ {-> execute('silent! normal! x')},
      \ {-> execute('silent! normal! vjjd')},
      \ {-> execute("silent! normal! \<C-v>jjlc::")},
      \ {-> execute('silent! normal! >>')},
      \ {-> execute('silent! normal! .')},
      \ {-> execute('silent! normal! 3.')},
      \ {-> execute('silent! undo')},
      \ {-> execute('silent! redo')},
      \ {-> execute('silent! undo ' . (undotree().seq_cur / 2))},
      \ {-> execute('silent! redo 10')},
      \ {-> execute('silent! earlier 5')},
      \ {-> execute('silent! later 7')},
      \ {-> execute('silent! .,+5s/q/r/g')},
      \ {-> execute('silent! %s/$/ /')},
      \ {-> execute('silent! g/logic/s/7:0/3:0/')},
      \ {-> execute('silent! .,+20g/end/d')},
      \ {-> execute('silent! .,+4g/./normal! Oins')},
      \ {-> execute('silent! .,+9g/./move 0')},
      \ {-> execute('silent! .,+9!sort')},
      \ {-> execute('silent! .,+9sort!')},
      \ {-> execute('silent! .,+3m$')},
      \ {-> execute('silent! .,+3t.')},
      \ {-> execute('silent! .,+3m-5')},
      \ {-> append(s:rnd(line('$') + 1), ['ap1', 'ap2'])},
      \ {-> append(line('$'), 'last')},
      \ {-> setline(s:rnd(line('$')) + 1, ['set1', 'set2'])},
      \ {-> setline(line('$') + 1, 'more')},
      \ {-> deletebufline('%', 1 + s:rnd(line('$')), line('$') - s:rnd(3))},
      \ {-> deletebufline('%', 1, 2)},
      \ {-> [setline(3, 'a'), append(1, 'b'), deletebufline('%', 5, 6), append(9, ['c', 'd']), setline(2, 'e')]},
      \ {-> [append(20, 'low'), append(2, 'high'), append(30, 'lowest')]},
      \ {-> [deletebufline('%', 12, 14), setline(4, 'up'), append(line('$'), 'z')]},
      \ {-> cavim#lsp#replace_changed_lines(bufnr('%'), getline(1, '$'), getline(1, 2) + ['new'] + getline(5, '$'))},
      \ ]
let s:bad = []
let s:rounds = 0
for s:n in range(600)
  if line('$') < 60
    call append(line('$'), s:body[1 : 200])
  endif
  call cursor(1 + s:rnd(line('$')), 1 + s:rnd(20))
  let s:names = []
  " Several at a time as well: Vim collects changes until it draws.
  for s:k in range(1 + s:rnd(3))
    let s:op = s:rnd(len(s:ops))
    call add(s:names, s:op)
    call call(s:ops[s:op], [])
  endfor
  call s:send()
  if s:model !=# s:text()
    call add(s:bad, [s:n, copy(s:names)])
    break
  endif
  let s:rounds += 1
  if s:n % 100 == 99
    call TTrue(s:server_agrees(), 'server has the text after ' . (s:n + 1) . ' edits')
  endif
endfor
call TEqual([s:rounds, s:bad], [600, []], 'the changes sent add up to the buffer')
call TTrue(s:whole < s:sent / 20, 'mostly changed lines: ' . s:whole . ' whole texts of ' . s:sent)
let s:dup = filter(range(1, len(s:versions) - 1), 's:versions[v:val] <= s:versions[v:val - 1]')
call TEqual(s:dup, [], 'every notification has a newer version (the server drops others)')

" All lines deleted, no end of line, a reload.
silent %delete _
call s:send()
call TEqual(s:model, "\n", 'emptied buffer')
call setline(1, ['module e;', 'endmodule'])
call s:send()
call TEqual(s:model, "module e;\nendmodule\n", 'filled again')
set noeol
call setline(2, 'endmodule // x')
call s:send()
call TEqual(s:model, "module e;\nendmodule // x", 'without an end of line')
call append(1, 'logic a;')
call s:send()
call TEqual(s:model, "module e;\nlogic a;\nendmodule // x", 'a line inserted without an end of line')
call TTrue(s:server_agrees(), 'server has the text without an end of line')
set eol
silent edit!
call TTrue(s:server_agrees(), 'server has the text after a reload')

" A buffer that is not shown.
let s:b = bufnr('%')
new
call setbufline(s:b, 2, 'hidden change')
call appendbufline(s:b, 5, ['h1', 'h2'])
close
call TTrue(s:server_agrees(), 'server has the text of a buffer changed in the background')

call TDone('test_sync')

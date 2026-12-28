" A server snippet accepted from the completion popup is expanded from a
" timer.  If the user leaves the window or edits the text before the
" timer runs, the expansion is dropped instead of landing somewhere else.
execute 'source' fnameescape(expand('<sfile>:p:h') . '/lib.vim')

let s:dir = TCopyFixture('extras')
call TEqual(cavim#extras#state('vim-vsnip'), 'loaded', 'vim-vsnip loaded')

let s:item = {'label': 'always_ff', 'insertTextFormat': 2,
      \ 'insertText': "always_ff @(posedge ${1:clk}) begin\n    $0\nend"}
let s:line = '    always_ff // here'

" Window A holds the label just inserted (cursor right after it); window B
" holds another file with the same text at the same place, so only the
" window/buffer check can tell them apart.
function! s:setup() abort
  silent! only!
  silent! %bwipeout!
  call writefile(['// unrelated', s:line, 'endmodule'], s:dir . '/b.sv')
  execute 'edit!' fnameescape(s:dir . '/b.sv')
  call writefile(['module a;', s:line, 'endmodule'], s:dir . '/a.sv')
  execute 'split' fnameescape(s:dir . '/a.sv')
  call cursor(2, len('    always_ff') + 1)
endfunction

" What CompleteDone calls, cursor right after the label.  (The real popup
" path in Insert mode is driven in a pty by test_extras_snippet.)
function! s:accept(item) abort
  call cavim#extras#expand_completed(a:item, 'always_ff')
endfunction

function! s:run_timers() abort
  for l:i in range(5)
    sleep 20m
  endfor
  call feedkeys("\<Esc>", 'xt')
  call vsnip#deactivate()
endfunction

" ---- normal case: expands in place --------------------------------------------
call s:setup()
call s:accept(s:item)
call s:run_timers()
call TEqual(getline(2), '    always_ff @(posedge clk) begin', 'expanded in place')
call TMatch(getline(4), '^\s\+end // here$', 'snippet closes before the rest of the line')
call TEqual(line('$'), 5, 'snippet lines inserted')

" ---- user switched windows before the timer ran -------------------------------
call s:setup()
call s:accept(s:item)
wincmd w
call s:run_timers()
call TEqual(getbufline(bufnr(s:dir . '/b.sv'), 1, '$'), ['// unrelated', s:line, 'endmodule'], 'other window untouched')
call TEqual(getbufline(bufnr(s:dir . '/a.sv'), 1, '$'), ['module a;', s:line, 'endmodule'], 'original buffer keeps the label')

" ---- user kept editing the same buffer -------------------------------------------
call s:setup()
call s:accept(s:item)
call setline(3, 'wire x; endmodule')
call s:run_timers()
call TEqual(getline(1, '$'), ['module a;', s:line, 'wire x; endmodule'], 'edited buffer: no expansion, text kept')

" ---- label no longer before the cursor (plain text item, no snippet) --------------
call s:setup()
call s:accept({'label': 'always_ff', 'insertText': 'always_ff'})
call s:run_timers()
call TEqual(getline(2), s:line, 'plain text item: nothing to expand')

call TDone('test_extras_expand')

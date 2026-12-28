" A buffer that Vim unloads with its unsaved lines (":bdelete!", ":q!" without
" 'hidden') is what the file on disk says from then on.  The server used to
" keep the dropped text, and a rename wrote to lines the file does not have.
execute 'source' fnameescape(expand('<sfile>:p:h') . '/lib.vim')
set nomore hidden
let s:dir = TCopyFixture('unloaded')
let s:leaf = s:dir . '/leaf.sv'
let s:mid = s:dir . '/mid.sv'
let s:disk = readfile(s:mid)

function! s:instances() abort
  let l:r = cavim#lsp#execute('lazyverilog.instanceIndex', [cavim#lsp#buffer_uri(), 'leaf'])
  return sort(map(copy(l:r.result.instances), 'split(v:val.hierarchical_path, "\\.")[-1]'))
endfunction
function! s:wait_instances(want) abort
  for _ in range(200)
    if s:instances() ==# a:want
      return 1
    endif
    sleep 50m
  endfor
  return 0
endfunction
" mid.sv with an instance and lines above it that nobody saves.
function! s:edit_mid() abort
  execute 'edit' fnameescape(s:mid)
  call append(1, ['    // one', '    // two'])
  call append(line('$') - 1, '    leaf U_GHOST (.clk(clk), .din(s1), .dout());')
  return bufnr('%')
endfunction

execute 'edit' fnameescape(s:leaf)
call TTrue(TWaitForServer(), 'server ready')
let s:leafbuf = bufnr('%')
call TTrue(s:wait_instances(['U_A', 'U_B']), 'instances of the saved text')

" ---- :bdelete! --------------------------------------------------------------
let s:b = s:edit_mid()
call TTrue(s:wait_instances(['U_A', 'U_B', 'U_GHOST']), 'instances of the edited text')
bdelete!
call TFalse(bufloaded(s:b), 'mid.sv is not loaded')
execute 'buffer' s:leafbuf
" The very next request, with no time for a timer in between.
call TEqual(s:instances(), ['U_A', 'U_B'], 'the dropped text is gone at once')

" The rename changes the two connections and nothing else.
call cursor(1, 1)
call search('\<din\>')
LspRename vin
let s:b = bufnr(s:mid)
call bufload(s:b)
call TEqual(getbufline(s:b, 1, '$'),
      \ map(copy(s:disk), 'substitute(v:val, "\\.din(", ".vin(", "")'), 'rename after :bdelete! edits the lines on disk')
silent wall
let s:disk = readfile(s:mid)

" ---- :q! of a window without 'hidden' ---------------------------------------
set nohidden
split
let s:b = s:edit_mid()
call TTrue(s:wait_instances(['U_A', 'U_B', 'U_GHOST']), 'instances of the edited text (2)')
quit!
call TFalse(bufloaded(s:b), 'mid.sv is not loaded after :q!')
call TEqual(s:instances(), ['U_A', 'U_B'], 'the dropped text is gone after :q!')

" ---- shown again: attached again, edits count --------------------------------
set hidden
let s:b = s:edit_mid()
call TTrue(s:wait_instances(['U_A', 'U_B', 'U_GHOST']), 'a reopened file is followed again')

" ---- :edit! reads the text again and closes nothing ---------------------------
let s:closed = 0
augroup test_unloaded
  autocmd User LspDetached let s:closed += 1
augroup END
edit!
call TTrue(s:wait_instances(['U_A', 'U_B']), 'the text :edit! read')
sleep 50m
call TEqual(s:closed, 0, ':edit! does not detach the buffer')
call append(line('$') - 1, '    leaf U_AFTER (.clk(clk), .vin(s1), .dout());')
call TTrue(s:wait_instances(['U_A', 'U_AFTER', 'U_B']), 'and later edits count')

call TDone('test_unloaded_buffer')

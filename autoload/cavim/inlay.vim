" Inlay hints refreshed right after a change (REVIEW item 57).  yegappan/lsp
" asks again only on CursorHold, so after :CvFormat, a rename or a code action
" the hints sat at stale places until the cursor rested for 'updatetime'.
" Here, a change in a Verilog buffer waits (without blocking) for the
" server's next diagnostics for it, i.e. until it has parsed the new text,
" then asks for the hints at once.  Patch lsp/0004 drops replies for older
" text, so only the latest is shown.  Nothing is asked while hints are off.

if exists('g:autoloaded_cavim_inlay')
  finish
endif
let g:autoloaded_cavim_inlay = 1

function! cavim#inlay#enabled() abort
  return !empty(get(cavim#config(), 'inlay_hints', 1))
        \ && exists('*LspOptionsGet') && get(LspOptionsGet(), 'showInlayHints', 0)
endfunction

" TextChanged / BufEnter / InsertLeave: at once, but what else comes before Vim is
" idle only once more then: ":g/x/normal A..." leaves Insert mode on every line.
" (The first at once, as a single change always was.)
let s:again = {}
function! cavim#inlay#changed(bnr) abort
  if has_key(s:again, a:bnr)
    let s:again[a:bnr] = 1
    return
  endif
  let s:again[a:bnr] = 0
  call timer_start(0, function('s:idle', [a:bnr]))
  call cavim#inlay#schedule(a:bnr)
endfunction

function! s:idle(bnr, timer) abort
  if remove(s:again, a:bnr)
    call cavim#inlay#schedule(a:bnr)
  endif
endfunction

" Refresh when the text differs from the hinted one.
function! cavim#inlay#schedule(bnr) abort
  if !cavim#inlay#enabled()
    call s:stop(a:bnr)
    return
  endif
  if !bufloaded(a:bnr)
        \ || getbufvar(a:bnr, 'cavim_inlay_tick', -1) == getbufvar(a:bnr, 'changedtick')
        \ || empty(cavim#lsp#server())
    return
  endif
  call s:stop(a:bnr)
  silent! call listener_flush(a:bnr)
  " Without diagnostics from the server draw them anyway, after a while.
  call setbufvar(a:bnr, 'cavim_inlay_timer',
        \ timer_start(cavim#lsp#parsed(a:bnr) ? 0 : 3000, function('s:draw', [a:bnr])))
endfunction

function! s:stop(bnr) abort
  let l:t = getbufvar(a:bnr, 'cavim_inlay_timer', -1)
  if l:t != -1
    call timer_stop(l:t)
    call setbufvar(a:bnr, 'cavim_inlay_timer', -1)
  endif
endfunction

" Diagnostics arrived: the server has parsed the last change.
function! cavim#inlay#on_diags() abort
  if get(b:, 'cavim_inlay_timer', -1) != -1 && cavim#lsp#parsed(bufnr('%'))
    call s:draw(bufnr('%'), 0)
  endif
endfunction

" The server knows more than when it answered: the first file opened was asked
" about before the modules it instantiates were read, or another file changed.
function! cavim#inlay#on_refresh(lspserver, request) abort
  call a:lspserver.fn.sendResponse(a:request, v:null, {})
  for l:b in getbufinfo({'bufloaded': 1})
    if has_key(l:b.variables, 'cavim_inlay_tick')
      call setbufvar(l:b.bufnr, 'cavim_inlay_tick', -1)
    endif
  endfor
  if cavim#lsp#is_attached(bufnr('%'))
    call cavim#inlay#schedule(bufnr('%'))
  endif
endfunction

function! s:draw(bnr, timer) abort
  let l:bnr = a:bnr
  if !bufloaded(l:bnr)
    return
  endif
  call s:stop(l:bnr)
  " Hints are drawn for the buffer in the current window (yegappan/lsp also
  " stops on BufLeave); another buffer is refreshed when it is entered.
  " The client draws in Normal mode only; InsertLeave asks for the text typed.
  if l:bnr != bufnr('%') || !cavim#inlay#enabled() || mode() =~# '^[iR]'
    return
  endif
  call setbufvar(l:bnr, 'cavim_inlay_tick', getbufvar(l:bnr, 'changedtick'))
  try
    call lsp#inlayhints#LspInlayHintsUpdateNow(l:bnr)
  catch
  endtry
endfunction

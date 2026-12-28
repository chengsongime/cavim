" The diagnostic of the cursor's line in the command line, for when it is not
" shown after the line (diag_virtual_text = 0): the most severe one, with
" "(+N)" for the others.  The result of a command stays until it is replaced:
" only a message of ours is cleared.

let s:shown = ''
let s:at = []

" CursorMoved: the message of another line.
function! cavim#diagline#moved() abort
  let l:at = [bufnr('%'), line('.')]
  if l:at == s:at
    return
  endif
  let s:at = l:at
  call s:show(empty(cavim#config().diag_virtual_text) ? cavim#diagline#text(l:at[0], l:at[1]) : '')
endfunction

" New diagnostics, or Insert mode is over: the message of the line the cursor
" stayed on, when the command line is empty or has the one before.
function! cavim#diagline#updated() abort
  let l:at = [bufnr('%'), line('.')]
  if mode() !=# 'n' || index(['verilog', 'systemverilog'], &filetype) < 0 || !empty(cavim#config().diag_virtual_text)
    return
  endif
  let l:text = cavim#diagline#text(l:at[0], l:at[1])
  if !empty(s:shown) && s:on_screen() ? l:text !=# s:shown : !empty(l:text) && s:blank()
    call s:show(l:text)
    let s:at = l:at
  endif
endfunction

" InsertLeave: Vim is still in Insert mode and says so in the command line.
function! cavim#diagline#insert_left() abort
  call timer_start(0, {-> cavim#diagline#updated()})
endfunction

function! cavim#diagline#text(bnr, lnum) abort
  let l:diags = exists('*lsp#diag#GetDiagsByLine') ? copy(lsp#diag#GetDiagsByLine(a:bnr, a:lnum)) : []
  if empty(l:diags)
    return ''
  endif
  call sort(l:diags, {a, b -> get(a, 'severity', 1) - get(b, 'severity', 1)})
  let l:more = len(l:diags) > 1 ? printf(' (+%d)', len(l:diags) - 1) : ''
  let l:text = get(['', 'E', 'W', 'I', 'H'], get(l:diags[0], 'severity', 1), 'E') . '> '
        \ . substitute(l:diags[0].message, '[[:cntrl:]]\+', ' ', 'g')
  let l:room = v:echospace - strdisplaywidth(l:more)
  if strdisplaywidth(l:text) > l:room
    while strdisplaywidth(l:text) > l:room - 3
      let l:text = strcharpart(l:text, 0, strchars(l:text) - 1)
    endwhile
    let l:text .= '...'
  endif
  return l:text . l:more
endfunction

function! s:show(text) abort
  if empty(a:text)
    if !empty(s:shown) && s:on_screen()
      echo ''
    endif
  else
    echo a:text
  endif
  let s:shown = a:text
endfunction

" Whether nothing is in the command line ('showcmd' and 'ruler' have their place).
function! s:blank() abort
  return join(map(range(1, v:echospace), 'screenstring(&lines - &cmdheight + 1, v:val)'), '') =~# '^\s*$'
endfunction

" Whether the command line still has our message, not one that came later.
function! s:on_screen() abort
  let l:row = &lines - &cmdheight + 1
  let l:want = strcharpart(s:shown, 0, 24)
  " The second cell of a wide character reads as a space or as nothing.
  let l:have = join(map(range(1, strdisplaywidth(l:want)), 'screenstring(l:row, v:val)'), '')
  return substitute(l:have, ' ', '', 'g') ==# substitute(l:want, ' ', '', 'g')
endfunction

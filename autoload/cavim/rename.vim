" Cavim — :LspRename.
"
" The client's own waits 2 seconds, takes no answer for "nothing to rename" and
" stays silent, after the server's notice of what it renamed.  This one waits
" like every other request, says why nothing was changed, asks first when places
" keep the old name, and shows the notice once the edit is made.

if exists('g:autoloaded_cavim_rename')
  finish
endif
let g:autoloaded_cavim_rename = 1

let s:running = 0
let s:notice = {}
let s:given_up = 0
let s:old = ''

" Returns the number of files changed.
function! cavim#rename#run(name) abort
  let l:srv = lsp#lsp#Server()
  if get(l:srv, 'name', '') !=# 'lazyverilog' || !l:srv.running || !l:srv.ready
    " Another language, or no server: the client says what is missing.
    call lsp#lsp#Rename(a:name)
    return 0
  endif
  let l:name = trim(a:name)
  if empty(l:name)
    let l:old = expand('<cword>')
    let l:name = trim(cavim#ui#input("Rename symbol '" . l:old . "' to: ", l:old))
    redraw | echo ''
    if empty(l:name)
      return 0
    endif
  endif
  let l:params = l:srv.fn.getTextDocPosition(v:true)
  let l:params.newName = l:name
  let s:running = 1
  let s:old = expand('<cword>')
  let s:notice = {}
  let s:given_up = 1
  try
    let l:reply = cavim#lsp#rpc('textDocument/rename', l:params)
    let s:given_up = has_key(l:reply, 'timeout')
  finally
    let s:running = 0
  endtry
  if has_key(l:reply, 'error')
    " The client has shown an error the server answered with (it has a code).
    if !has_key(l:reply.error, 'code')
      call cavim#ui#error('Rename: nothing was changed: ' . l:reply.error.message)
    endif
    return 0
  endif
  if type(l:reply.result) != v:t_dict || empty(get(l:reply.result, 'changes', get(l:reply.result, 'documentChanges', {})))
    call cavim#ui#warn('Rename: nothing to rename here')
    return 0
  endif
  if !s:agreed(s:notice)
    call cavim#ui#echo('Rename: cancelled, nothing was changed')
    return 0
  endif
  " Names in branches this configuration leaves out are renamed on purpose.
  let l:uris = type(get(l:reply.result, 'changes')) == v:t_dict ? keys(l:reply.result.changes)
        \ : map(copy(l:reply.result.documentChanges), 'get(get(v:val, "textDocument", {}), "uri", "")')
  let l:before = cavim#connect#lines_of(map(filter(l:uris, '!empty(v:val)'), 'cavim#lsp#fname_from_uri(v:val)'))
  let l:files = cavim#lsp#apply_workspace_edit(l:reply.result, 'confirmed-directives', 1)
  if l:files > 0
    " u takes it back in one file only (CHI run, C53).
    let l:note = cavim#lsp#unsaved_note('; ', '') . (l:files > 1 ? '; :cvundo takes all back' : '')
    call cavim#connect#remember_rename(s:old . ' -> ' . l:name, l:before)
    if empty(get(s:notice, 'summary', '')) && empty(get(s:notice, 'locations', []))
      let l:places = s:places(l:reply.result)
      call s:result(printf('Rename: %s -> %s, %d place%s%s', s:old, l:name, l:places, l:places == 1 ? '' : 's',
            \ l:files == 1 ? '' : ' in ' . l:files . ' files'), l:note, 'None',
            \ s:connected_port(l:before) ? ' (this port only: the nets connected to it keep their names)' : '')
      let l:note = ''
    endif
    call s:show(s:notice, l:note)
    call cavim#nav#outline_refresh()
  endif
  return max([0, l:files])
endfunction

" Whether the old name is a port in these files (as they were) that an instance
" connects by name.  A parameter is written the same way there.
function! s:connected_port(files) abort
  let l:name = escape(s:old, '$')
  let l:text = flattennew(values(a:files))
  return match(l:text, '\C\<\%(input\|output\|inout\)\>[^;/]*\<' . l:name . '\>') >= 0
        \ && match(l:text, '\C\%(^\|[^[:alnum:]_$\])]\)\.\s*' . l:name . '\>\s*[(,]') >= 0
endfunction

" The number of edits of a WorkspaceEdit.
function! s:places(edit) abort
  let l:lists = type(get(a:edit, 'changes')) == v:t_dict ? values(a:edit.changes)
        \ : map(copy(get(a:edit, 'documentChanges', [])), 'get(v:val, "edits", [])')
  let l:n = 0
  for l:edits in l:lists
    let l:n += len(l:edits)
  endfor
  return l:n
endfunction

" Server notification: what a rename did besides, and the places it left.  It
" comes before the answer; one for a rename that was given up is not shown.
function! cavim#rename#on_notice(lspserver, reply) abort
  let l:params = get(a:reply, 'params', {})
  if s:running
    let s:notice = l:params
  elseif !s:given_up
    call s:show(l:params, '')
  endif
endfunction

" Whether the user wants the rename, after a look at the places it leaves.
function! s:agreed(notice) abort
  let l:question = s:question(a:notice)
  if empty(l:question)
    return 1
  endif
  let l:places = get(a:notice, 'locations', [])
  let l:win = win_getid()
  if !empty(l:places)
    call s:preview('Nothing is renamed yet. The old name stays at these places (manual update needed):', l:places)
  endif
  try
    return cavim#ui#confirm(l:question, "&Rename\n&Cancel", 2)
  finally
    if !empty(l:places)
      call cavim#ui#close_preview()
      call win_gotoid(l:win)
    endif
  endtry
endfunction

" What to ask before a rename that changes the bodies of macros or leaves
" places with the old name; '' for none.
function! s:question(notice) abort
  let l:changed = get(a:notice, 'macros_changed', 0)
  let l:lines = []
  if l:changed
    call add(l:lines, printf('Rename changes %d macro bod%s (%s%s)', l:changed, l:changed == 1 ? 'y' : 'ies',
          \ l:changed == 1 ? '' : 'first: ', fnamemodify(a:notice.macro_changed, ':t')))
  endif
  let l:by_hand = 0
  for [l:key, l:what] in [['must', 'must be changed by hand'], ['left', 'may need a change by hand']]
    let l:count = get(a:notice, 'macros_' . l:key, 0)
    if l:count
      call add(l:lines, printf('%s (%s%s) %s', l:count == 1 ? '1 place in a macro' : l:count . ' places in macros',
            \ l:count == 1 ? '' : 'first: ', fnamemodify(a:notice['macro_' . l:key], ':t'), l:what))
      let l:by_hand = 1
    endif
  endfor
  let l:others = s:count(a:notice) - get(a:notice, 'macros_must', 0) - get(a:notice, 'macros_left', 0)
  if l:others > 0
    call add(l:lines, printf('%d place%s may use the old name and stay%s as %s', l:others, l:others == 1 ? '' : 's',
          \ l:others == 1 ? 's' : '', l:others == 1 ? 'it is' : 'they are'))
    let l:by_hand = 1
  endif
  return empty(l:lines) ? '' : join(l:lines, "\n") . (l:by_hand ? '; rename anyway?' : '; rename?')
endfunction

" What was done, then the note ('; ...': what is not saved, :cvundo), then the rest.
" Where the first two do not fit on the line, the note comes first there: it says
" what is left to do.
function! s:result(done, note, hl, rest) abort
  let l:short = empty(a:note) || cavim#ui#fits(a:done . a:note) ? ''
        \ : 'Rename: ' . a:note[2:] . '; ' . substitute(a:done, '^Rename: ', '', '') . a:rest
  call cavim#ui#result(a:done . a:note . a:rest, a:hl, l:short)
endfunction

" note: what the last message says besides.
function! s:show(notice, note) abort
  let l:places = get(a:notice, 'locations', [])
  if !empty(get(a:notice, 'summary', ''))
    call s:result('Rename: ' . a:notice.summary, empty(l:places) ? a:note : '', 'None', '')
  endif
  if empty(l:places)
    return
  endif
  call s:preview('Rename applied. Unresolved locations (manual update needed):', l:places)
  call s:quickfix(l:places)
  call s:result(s:count(a:notice) . ' unresolved rename location(s); see preview window, or :cfirst and :cn', a:note, 'WarningMsg', '')
endfunction

" The same places as a quickfix list of their own, for :cn.  The column is the first
" with the old name in the text as it is now.
function! s:quickfix(places) abort
  let l:items = []
  let l:lines = {}
  for l:place in a:places
    let l:m = matchlist(l:place, '^\(.\{-1,}\):\(\d\+\)\%(: \(.*\)\)\?$')
    if empty(l:m)
      continue
    endif
    let l:file = l:m[1]
    if !has_key(l:lines, l:file)
      let l:lines[l:file] = bufloaded(l:file) ? getbufline(bufnr(l:file), 1, '$')
            \ : filereadable(l:file) ? readfile(l:file) : []
    endif
    let l:text = get(l:lines[l:file], l:m[2] - 1, '')
    call add(l:items, {'filename': l:file, 'lnum': str2nr(l:m[2]), 'type': 'W', 'text': l:m[3],
          \ 'col': empty(s:old) ? 0 : match(l:text, '\C\<\V' . escape(s:old, '\') . '\m\>') + 1})
  endfor
  if !empty(l:items)
    call setqflist([], ' ', {'title': 'Cavim Rename', 'items': l:items})
  endif
endfunction

function! s:preview(title, places) abort
  call cavim#ui#preview('Rename: Unresolved', [a:title, ''] + map(copy(a:places), '"  " . v:val'))
endfunction

" The number of places left; the last line stands for those that are not listed.
function! s:count(notice) abort
  let l:cut = get(a:notice, 'cut', 0)
  return len(get(a:notice, 'locations', [])) + (l:cut ? l:cut - 1 : 0)
endfunction

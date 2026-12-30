" Slang reports half-open spans in physical source bytes. Text properties
" follow buffers through splits and never change the HDL or its undo history.
let s:type = 'CavimInactive'
let s:conditional = '\C`\%(ifn\=def\|elsif\|else\|endif\)\>'

function! s:clear(bnr) abort
  " (Painted once: an undo brings properties back that were removed.)
  if bufloaded(a:bnr) && getbufvar(a:bnr, 'cv_pp_painted', 0)
    call prop_remove({'bufnr': a:bnr, 'type': s:type, 'all': 1})
  endif
endfunction

" a:spans: [[line, column, line, column behind it], ...], one per line: a
" property over several lines can be torn by setbufline() followed by
" deletebufline() (Vim E685).
function! s:paint(bnr, spans) abort
  call s:clear(a:bnr)
  if empty(a:spans) || !cavim#config().inactive_highlight
    return
  endif
  if empty(prop_type_get(s:type))
    call prop_type_add(s:type, {'highlight': s:type, 'combine': 0})
  endif
  call prop_add_list({'bufnr': a:bnr, 'type': s:type}, a:spans)
  call setbufvar(a:bnr, 'cv_pp_painted', 1)
endfunction

" The spans of a view.  A server before 2026-12-23 has only the branches.
function! s:spans(bnr, view) abort
  if has_key(a:view, 'spans')
    return a:view.spans
  endif
  let l:spans = []
  for l:b in filter(copy(get(a:view, 'branches', [])), '!v:val.active')
    let l:lines = getbufline(a:bnr, l:b.first, l:b.last)
    for l:i in range(len(l:lines))
      let l:lnum = l:b.first + l:i
      let l:from = l:i ? 1 : l:b.col
      let l:to = l:lnum == l:b.last ? l:b.endcol : strlen(l:lines[l:i]) + 1
      if l:to > l:from
        call add(l:spans, [l:lnum, l:from, l:lnum, l:to])
      endif
    endfor
  endfor
  return l:spans
endfunction

function! s:reply(bnr, seq, tick, srv, result, error) abort
  if !bufloaded(a:bnr) || get(s:seq, a:bnr) != a:seq
        \ || getbufvar(a:bnr, 'changedtick') != a:tick
    return
  endif
  if empty(a:error) && type(a:result) == v:t_dict
    call s:paint(a:bnr, s:spans(a:bnr, a:result))
  else
    call s:clear(a:bnr)
  endif
endfunction

function! s:refresh(bnr, seq, timer) abort
  " A buffer in no window has no shading to show; BufEnter asks for it. A rename
  " in 58 files asked 58 times, and :wall waited behind that.
  if !bufloaded(a:bnr) || get(s:seq, a:bnr) != a:seq
        \ || empty(win_findbuf(a:bnr)) && !has_key(s:hidden_too, a:bnr)
    return
  endif
  if has_key(s:hidden_too, a:bnr)
    call remove(s:hidden_too, a:bnr)
  endif
  let l:srv = cavim#lsp#server()
  if empty(l:srv) || !cavim#config().inactive_highlight
    call s:clear(a:bnr)
    return
  endif
  call listener_flush(a:bnr)
  let l:Cb = function('s:reply', [a:bnr, a:seq, getbufvar(a:bnr, 'changedtick')])
  call cavim#lsp#functions().rpc_a('workspace/executeCommand', {'command': 'lazyverilog.preprocessorView',
        \ 'arguments': [cavim#lsp#buffer_uri(a:bnr), 0, '', 'spans']}, l:Cb)
endfunction

function! cavim#preproc#schedule(bnr) abort
  " Once per line of ":g/x/normal A...": a running timer is not replaced.
  if has_key(s:timers, a:bnr)
    let s:seq[a:bnr] += 1
    let s:touched[a:bnr] = reltime()
    return
  endif
  if !bufloaded(a:bnr) || !empty(getbufvar(a:bnr, '&buftype'))
    return
  endif
  let s:seq[a:bnr] = get(s:seq, a:bnr) + 1
  let s:touched[a:bnr] = reltime()
  let s:timers[a:bnr] = timer_start(180, function('s:due', [a:bnr]))
endfunction

function! s:due(bnr, timer) abort
  let l:left = 180 - float2nr(reltimefloat(reltime(s:touched[a:bnr])) * 1000)
  if l:left > 5
    let s:timers[a:bnr] = timer_start(l:left, function('s:due', [a:bnr]))
    return
  endif
  call remove(s:timers, a:bnr)
  call s:refresh(a:bnr, s:seq[a:bnr], a:timer)
endfunction

let s:timers = {}
let s:touched = {}
let s:hidden_too = {}
let s:seq = {}

" With an argument (the configuration changed) also the hidden ones.
function! cavim#preproc#refresh_all(...) abort
  for l:b in getbufinfo({'bufloaded': 1})
    if l:b.name =~? '\.\%(svh\=\|vh\=\)$' || (l:b.name =~# '\.\%(h\|vi\|vinc\|vlib\)$' && getbufvar(l:b.bufnr, '&filetype') =~# 'verilog$')
      if a:0
        let s:hidden_too[l:b.bufnr] = 1
      endif
      call cavim#preproc#schedule(l:b.bufnr)
    endif
  endfor
endfunction

function! s:query(uri, lines) abort
  let l:bnr = cavim#lsp#file_bufnr(cavim#lsp#fname_from_uri(a:uri))
  if bufloaded(l:bnr)
    call listener_flush(l:bnr)
  endif
  let l:r = cavim#lsp#execute('lazyverilog.preprocessorView',
        \ [a:uri, 1, join(a:lines, "\n") . "\n"])
  return l:r.ok && type(l:r.result) == v:t_dict ? l:r.result : {}
endfunction

function! s:predefine_location(target) abort
  let l:list = a:target.source =~# '^+define+ '
  if !l:list && a:target.source !~# '^\%(cavim\|lazyverilog\)\.toml'
    return ['', 0]
  endif
  let l:file = l:list ? strpart(a:target.source, strlen('+define+ ')) : cavim#eda#find_toml(expand('%:p'))
  let l:name = matchstr(a:target.body, '\C`define\s\+\zs\h\w*')
  if empty(l:name) || !filereadable(l:file)
    return ['', 0]
  endif
  let l:nr = cavim#lsp#file_bufnr(l:file)
  let l:lines = bufloaded(l:nr) ? getbufline(l:nr, 1, '$') : readfile(l:file)
  let l:in_defines = 0
  for l:i in range(len(l:lines))
    let l:line = l:lines[l:i]
    if l:list
      if l:line !~# '^\s*\%(#\|//\)' && l:line =~# '+define+.*\<' . l:name . '\>'
        return [l:file, l:i+1]
      endif
    else
      if l:line =~# '^\s*define\s*='
        let l:in_defines = 1
      endif
      if l:in_defines && l:line =~# '["'']' . l:name . '\%([="'']\)'
        return [l:file, l:i+1]
      endif
      if l:line =~# ']'
        let l:in_defines = 0
      endif
    endif
  endfor
  return ['', 0]
endfunction

" Why gd or gr finds nothing at the cursor, if it is that the text there is
" inactive; the client library asks (its patch 0025).
function! cavim#preproc#not_found_reason() abort
  let l:lines = getline(1, '$')
  if match(l:lines, s:conditional) < 0
    return ''
  endif
  for l:b in get(s:query(cavim#lsp#buffer_uri(), l:lines), 'branches', [])
    if !l:b.active && (l:b.first < line('.') || (l:b.first == line('.') && l:b.col <= col('.')))
          \ && (line('.') < l:b.last || (line('.') == l:b.last && col('.') < l:b.endcol))
      return 'inactive code (' . l:b.condition . ')'
    endif
  endfor
  return ''
endfunction

" The branch's own column is where its directive ends.
function! s:directive_col(branch) abort
  return strridx(strpart(getline(a:branch.first), 0, a:branch.col - 1), '`') + 1
endfunction

function! cavim#preproc#show(jump) abort
  let l:view = s:query(cavim#lsp#buffer_uri(), getline(1, '$'))
  if !has_key(l:view, 'branches')
    call cavim#ui#warn('CvMacro: no current preprocessor snapshot')
    return 0
  endif
  call s:paint(bufnr('%'), s:spans(bufnr('%'), l:view))
  let l:lines = []
  let l:target = {}
  for l:b in l:view.branches
    " From its directive on: `ifdef A x = 1; `else x = 0; `endif has two on one line.
    if (l:b.first < line('.') || (l:b.first == line('.') && s:directive_col(l:b) <= col('.')))
          \ && (line('.') < l:b.last || (line('.') == l:b.last && col('.') < l:b.endcol))
      call add(l:lines, (l:b.active ? 'Active: ' : 'Inactive: ') . l:b.condition)
      let l:target = l:b
    endif
  endfor
  for l:m in l:view.calls
    if l:m.at == line('.') && l:m.col <= col('.') && col('.') < l:m.col + strlen(l:m.name)
      let l:target = l:m
      if !empty(get(l:m, 'parent', ''))
        call add(l:lines, l:m.name . ' (argument of ' . l:m.parent . ')')
      else
        call add(l:lines, l:m.name . ' -> ' . (empty(l:m.expansion) ? '(empty)' : l:m.expansion))
      endif
      break
    endif
  endfor
  if empty(l:target)
    call cavim#ui#warn('CvMacro: place the cursor on a macro call or inside a conditional branch')
    return 0
  endif
  let l:file = cavim#lsp#fname_from_uri(l:target.uri)
  if a:jump
    let l:lnum = l:target.line
    if empty(l:file)
      let [l:file, l:lnum] = s:predefine_location(l:target)
    endif
    if empty(l:file) || !l:lnum
      call cavim#ui#warn('CvMacroDef: ' . (empty(l:target.source) ? 'no active definition' : l:target.source))
      return 0
    endif
    normal! m'
    if cavim#lsp#file_bufnr(l:file) != bufnr('%')
      execute 'hide edit ' . fnameescape(l:file)
    endif
    call cursor(l:lnum, 1)
    return 1
  endif
  if !empty(l:target.source)
    call add(l:lines, 'From ' . l:target.source . (empty(l:file) ? '' : ' ' . l:file . ':' . l:target.line))
    call extend(l:lines, split(l:target.body, "\n"))
  endif
  return popup_atcursor(l:lines, {'moved': 'any', 'border': [], 'padding': [0,1,0,1],
        \ 'maxheight': max([4, &lines/2]), 'maxwidth': max([30, &columns-6])})
endfunction

" Whole-document edits are common. Compare each inactive body together with
" its directive, in source order, so active-only rewrites can still proceed.
function! cavim#preproc#blocked(uri, edits) abort
  let l:file = cavim#lsp#fname_from_uri(a:uri)
  let l:bnr = cavim#lsp#file_bufnr(l:file)
  let l:old = bufloaded(l:bnr) ? getbufline(l:bnr, 1, '$')
        \ : cavim#lsp#file_lines(l:file)
  if match(l:old, s:conditional) < 0
    return ''
  endif
  let l:view = s:query(a:uri, l:old)
  if !has_key(l:view, 'branches')
    return 'cannot verify conditional branches against current text'
  endif
  let l:after = join(cavim#lsp#apply_text_edits_to_lines(l:old, a:edits), "\n") . "\n"
  let l:pos = 0
  let l:end = [0, 0]
  for l:b in l:view.branches
    if l:b.active
      continue
    endif
    let l:chunk = l:old[l:b.first-1 : l:b.last-1]
    if l:b.last <= len(l:old)
      let l:chunk[-1] = strpart(l:chunk[-1], 0, l:b.endcol-1)
    endif
    " `ifdef then `elsif, both inactive: the first ends within the line of the
    " second's directive, after its indentation, and nothing comes between.
    let l:next = l:b.first == l:end[0]
    if l:next
      let l:chunk[0] = strpart(l:chunk[0], l:end[1] - 1)
    endif
    let l:end = [l:b.last, l:b.endcol]
    let l:body = join(l:chunk, "\n")
    let l:at = stridx(l:after, l:body, l:pos)
    if l:at < 0 || l:next && l:at > l:pos
      return 'inactive branch at line ' . l:b.first . ' (' . l:b.condition . ')'
    endif
    let l:pos = l:at + strlen(l:body)
  endfor
  return ''
endfunction

" By name; what the project really reads is the server's to say, which ignores
" the others.  A filelist with another name is noticed at the next command.
function! cavim#preproc#is_filelist(path) abort
  return a:path =~? '\.\%(f\|vf\|fl\|flist\|filelist\|lst\|list\|vc\|files\)$'
endfunction

function! cavim#preproc#filelist(path) abort
  if !empty(cavim#lsp#server())
    call cavim#lsp#notify('workspace/didChangeWatchedFiles',
          \ {'changes': [{'uri': cavim#lsp#uri_from_fname(a:path), 'type': 2}]})
    call cavim#preproc#refresh_all(1)
  endif
endfunction

" :CvInst and completion create a skeleton before asking for a WorkspaceEdit.
" Check the insertion point before that first local mutation.
function! cavim#preproc#can_insert(lnum) abort
  let l:lines = getline(1, '$')
  if match(l:lines, s:conditional) < 0
    return 1
  endif
  let l:view = s:query(cavim#lsp#buffer_uri(), l:lines)
  if !has_key(l:view, 'branches')
    call cavim#ui#warn('Inst: cannot verify conditional branches against current text')
    return 0
  endif
  for l:b in l:view.branches
    if !l:b.active && l:b.first < a:lnum && a:lnum <= l:b.last
      call cavim#ui#warn('Inst: inactive branch (' . l:b.condition . ')')
      return 0
    endif
  endfor
  return 1
endfunction

" C3. Keep only explicit baselines across requests, scoped to project + module.
let s:baselines = {}

function! s:index(items, key) abort
  let l:out = {}
  for l:item in a:items
    let l:out[l:item[a:key]] = l:item
  endfor
  return l:out
endfunction

" A scan with `groups`: the instances of one place with the same interface and
" connections, described once, with their `paths` (`path` is the first).  An
" older server describes every instance.
function! cavim#impact#grouped(scan) abort
  if has_key(a:scan, 'instances')
    let a:scan.groups = map(remove(a:scan, 'instances'), 'extend(v:val, {"paths": [v:val.path]})')
  endif
  for l:g in a:scan.groups
    let l:g.path = l:g.paths[0]
  endfor
  return a:scan
endfunction

" "file:line: message" of an error the server located, for a one-line notice.
function! cavim#impact#where(error) abort
  let l:f = cavim#lsp#fname_from_uri(a:error.uri)
  return printf('%s:%d: %s', empty(l:f) ? '?' : fnamemodify(l:f, ':~:.'), a:error.line, a:error.message)
endfunction

" Why a scan is partial.
function! cavim#impact#why(scan) abort
  if has_key(a:scan, 'stopped')
    return 'the elaboration stopped ' . a:scan.stopped
  endif
  if get(a:scan, 'limit', v:false)
    return 'the design has more instances or levels than the search goes through'
  endif
  return 'incomplete design, ' . (type(get(a:scan, 'firstError')) == v:t_dict
        \ ? 'fix this error first: ' . cavim#impact#where(a:scan.firstError)
        \ : 'check diagnostics')
endfunction

" Of an instance that the elaborated design does not have, why not.
function! cavim#impact#unused(why) abort
  return get({'off': 'in a generate branch that is off, or below one',
        \ 'outside': 'not below [design].top',
        \ 'error': 'an error leaves open what is in use there',
        \ 'ifdef': 'in text that an `ifdef switches off',
        \ 'no top': 'below no top whose parameters are known'}, a:why, a:why)
endfunction

function! s:issue(report, inst, at, kind, detail) abort
  let l:uri = empty(get(a:at, 'uri', '')) ? a:inst.uri : a:at.uri
  if empty(l:uri)
    let a:report.partial = 1
    return
  endif
  " An undeclared 1-bit net connects like a declared one: worth a line, since
  " it can be a typo, but nothing about the interface.
  if a:kind !=# 'IMPLICIT NET'
    let a:report.affected = 1
  endif
  if a:kind =~# '^\%(MISSING\|STALE\) '
    let a:report.update = 1
  endif
  call add(a:report.items, [cavim#lsp#fname_from_uri(l:uri), max([1, get(a:at, 'line', a:inst.line)]),
        \ substitute(printf('  %s  %s', a:kind, a:detail), '[\r\n]', ' ', 'g')])
endfunction

" Resolve written connections before comparing formals. An explicit .p()
" occupies its slot. A wildcard only covers ports that actually resolved.
function! s:bindings(report, inst, old, field, written, kind) abort
  let l:formals = a:inst[a:field]
  let l:known = s:index(l:formals, 'name')
  let l:previous = get(a:old, a:field, [])
  let l:map = {}
  let l:n = 0
  for l:b in a:inst[a:written]
    if l:b.kind ==# 'wildcard'
      continue
    endif
    let l:name = l:b.name
    if empty(l:name)
      let l:name = get(get(l:formals, l:n, {}), 'name', '')
      let l:was = get(get(l:previous, l:n, {}), 'name', '')
      let l:n += 1
      if empty(l:name)
        call s:issue(a:report, a:inst, l:b, 'STALE ' . a:kind, 'position ' . l:n)
        continue
      elseif !empty(l:was) && l:was !=# l:name
        call s:issue(a:report, a:inst, l:b, 'REBOUND ' . a:kind,
              \ printf('#%d %s -> %s', l:n, l:was, l:name))
      endif
    endif
    if !has_key(l:known, l:name)
      call s:issue(a:report, a:inst, l:b, 'STALE ' . a:kind, '.' . l:name)
    elseif has_key(l:map, l:name)
      call s:issue(a:report, a:inst, l:b, 'DUPLICATE ' . a:kind, '.' . l:name)
    endif
    let l:map[l:name] = l:b
  endfor
  for l:prev in l:previous
    if !has_key(l:known, l:prev.name) && !has_key(l:map, l:prev.name)
      call s:issue(a:report, a:inst, a:inst, 'REMOVED ' . a:kind, l:prev.name)
    endif
  endfor
  return l:map
endfunction

function! s:params(report, inst, old) abort
  let l:overrides = s:bindings(a:report, a:inst, a:old, 'params', 'overrides', 'PARAM')
  let l:previous = s:index(get(a:old, 'params', []), 'name')
  for l:p in a:inst.params
    let l:at = get(l:overrides, l:p.name, a:inst)
    let l:prev = get(l:previous, l:p.name, {})
    if empty(l:p.value)
      call s:issue(a:report, a:inst, l:at, 'UNRESOLVED PARAM', l:p.name)
    elseif empty(l:prev)
      if !empty(a:old)
        call s:issue(a:report, a:inst, l:at, 'ADDED PARAM', l:p.name . ' = ' . l:p.value)
      endif
    elseif l:p.value !=# l:prev.value || l:p.override !=# l:prev.override
          \ || (empty(l:p.override) && l:p.default !=# l:prev.default)
      let l:was = empty(l:prev.override) ? l:prev.default : l:prev.override
      let l:now = empty(l:p.override) ? l:p.default : l:p.override
      call s:issue(a:report, a:inst, l:at, 'PARAM', printf('%s %s -> %s (%s -> %s)',
            \ l:p.name, l:prev.value, l:p.value, l:was, l:now))
    endif
  endfor
endfunction

function! s:bits(port) abort
  return a:port.bits ? string(a:port.bits) : '?'
endfunction

function! s:ports(report, inst, old) abort
  let l:bindings = s:bindings(a:report, a:inst, a:old, 'ports', 'bindings', 'PORT')
  let l:previous = s:index(get(a:old, 'ports', []), 'name')
  for l:p in a:inst.ports
    let l:at = get(l:bindings, l:p.name, a:inst)
    let l:prev = get(l:previous, l:p.name, {})
    let l:new = empty(l:prev) && !empty(a:old)
    let l:missing = !has_key(l:bindings, l:p.name) && !has_key(l:p, 'actual')
          \ && index(get(a:inst, 'byName', []), l:p.name) < 0
    let l:typeless = index(['interface', 'several signals'], l:p.direction) >= 0
    " `.p()` is no connection for an interface: nothing CvUpdate can add.
    if l:p.direction ==# 'interface' && l:missing
      call s:issue(a:report, a:inst, a:inst, 'UNCONNECTED INTERFACE', l:p.name . ' ' . l:p.type)
      continue
    endif
    if l:missing || l:new
      let l:kind = l:missing ? (l:new ? 'MISSING ADDED PORT' : 'MISSING PORT') : 'ADDED PORT'
      call s:issue(a:report, a:inst, l:at, l:kind, l:p.name . ' ' . l:p.direction . ' ' . l:p.type)
    endif
    if !empty(l:prev)
      if l:prev.direction !=# l:p.direction
        call s:issue(a:report, a:inst, l:at, 'DIRECTION', l:p.name . ' ' . l:prev.direction . ' -> ' . l:p.direction)
      endif
      if l:prev.bits != l:p.bits
        call s:issue(a:report, a:inst, l:at, 'WIDTH', printf('%s %s -> %s bits',
              \ l:p.name, s:bits(l:prev), s:bits(l:p)))
      elseif l:prev.type !=# l:p.type
        call s:issue(a:report, a:inst, l:at, 'TYPE', l:p.name . ' ' . l:prev.type . ' -> ' . l:p.type)
      endif
    endif
    if get(l:at, 'kind', '') ==# 'open' || l:missing || l:typeless
      continue
    endif
    let l:actual = get(l:p, 'actual', {})
    if !l:p.bits || !get(l:actual, 'bits', 0)
      call s:issue(a:report, a:inst, l:at, 'UNRESOLVED PORT', l:p.name)
    elseif l:actual.bits != l:p.bits
      call s:issue(a:report, a:inst, l:at, 'WIDTH MISMATCH', printf('%s formal %d, actual %d (%s%s)',
            \ l:p.name, l:p.bits, l:actual.bits, l:actual.expr, get(l:actual, 'implicit', 0) ? ', implicit net' : ''))
    elseif get(l:actual, 'implicit', 0)
      call s:issue(a:report, a:inst, l:at, 'IMPLICIT NET', l:p.name . ' ' . l:actual.expr)
    endif
  endfor
endfunction

" The issues of the instances of inst that were like old ({}: no baseline or
" not in it): items are [file, line, text to follow the path].
function! s:issues(inst, old, added) abort
  let l:r = {'items': [], 'affected': 0, 'update': 0, 'partial': 0}
  if a:added
    call s:issue(l:r, a:inst, a:inst, 'ADDED INSTANCE', a:inst.module)
  endif
  call s:params(l:r, a:inst, a:old)
  call s:ports(l:r, a:inst, a:old)
  return l:r
endfunction

function! s:report(current, base) abort
  let l:r = {'items': [], 'paths': {}, 'updates': {}, 'partial': a:current.partial || get(a:base, 'partial', 0)}
  let l:old = {}
  let l:groups = get(a:base, 'groups', [])
  for l:n in range(len(l:groups))
    for l:path in l:groups[l:n].paths
      let l:old[l:path] = l:n
    endfor
  endfor
  let l:total = len(l:old)
  let l:found = {}
  for l:inst in a:current.groups
    " Most copies were alike before too: compare each kind once.
    let l:known = {}
    for l:path in l:inst.paths
      let l:n = empty(l:old) ? -1 : get(l:old, l:path, -1)
      let l:total -= l:n >= 0
      if !has_key(l:known, l:n)
        let l:known[l:n] = s:issues(l:inst, l:n < 0 ? {} : l:groups[l:n], l:n < 0 && !empty(a:base) && !a:base.partial)
        let l:r.partial = l:r.partial || l:known[l:n].partial
      endif
      if !empty(l:known[l:n].items)
        let l:found[l:path] = l:known[l:n]
      endif
    endfor
  endfor
  for l:path in sort(keys(l:found))
    if l:found[l:path].affected
      let l:r.paths[l:path] = 1
    endif
    if l:found[l:path].update
      let l:r.updates[l:path] = 1
    endif
    for [l:file, l:lnum, l:text] in l:found[l:path].items
      call add(l:r.items, {'filename': l:file, 'lnum': l:lnum, 'text': l:path . l:text})
    endfor
  endfor
  " A removed instance has no reliable live line. Never jump to a stale offset.
  let l:r.absent = l:total
  return l:r
endfunction

" Only current missing/stale bindings are automatic update candidates.
" Historical changes and width warnings remain visible in the C3 report.
function! cavim#impact#updates(current) abort
  return s:report(a:current, {}).updates
endfunction

" The file of module when a buffer has it with unsaved changes, else ''.
function! s:unsaved(module) abort
  for l:b in getbufinfo({'bufmodified': 1, 'bufloaded': 1})
    if cavim#lsp#is_attached(l:b.bufnr)
          \ && match(getbufline(l:b.bufnr, 1, '$'), '\C^\s*module\s\+\%(automatic\s\+\|static\s\+\)\=' . a:module . '\>') >= 0
      return fnamemodify(l:b.name, ':t')
    endif
  endfor
  return ''
endfunction

" The instances that the source text has, but not below [design].top (names): they are
" not elaborated, and a changed port breaks them all the same.
function! s:elsewhere(module) abort
  let l:toml = cavim#eda#find_toml(expand('%:p'))
  let l:tops = empty(l:toml) ? [] : split(cavim#eda#read_design(l:toml).top, '[ ,]\+')
  let l:at = {}
  for l:g in empty(l:tops) ? [] : get(cavim#index#groups(cavim#lsp#buffer_uri(), [a:module]), 'groups', [])
    let l:key = printf('%s:%d', fnamemodify(cavim#lsp#fname_from_uri(l:g.file_uri), ':~:.'), l:g.line)
    let l:at[l:key] = get(l:at, l:key, 0) || l:g.module_name !=# a:module || index(l:tops, l:g.modules[0]) >= 0
  endfor
  let l:out = sort(keys(filter(l:at, '!v:val')))
  return empty(l:out) ? '' : printf('; %d more not below [design].top: %s', len(l:out), l:out[0]) . (len(l:out) > 1 ? ', ...' : '')
endfunction

" a:1: what was just done, for :CvUpdate to say before the result; a:2: what was
" left, for the end of it.
function! cavim#impact#run(arg, capture, ...) abort
  let l:module = cavim#names#given(empty(a:arg) ? cavim#instpath#module() : a:arg)
  if empty(l:module)
    call cavim#ui#error('CvImpact: specify a module name')
    return
  endif
  for l:b in getbufinfo({'bufmodified': 1, 'bufloaded': 1})
    if cavim#lsp#is_attached(l:b.bufnr)
      call listener_flush(l:b.bufnr)
    endif
  endfor
  let l:reply = cavim#lsp#execute('lazyverilog.interfaceImpact',
        \ [cavim#lsp#buffer_uri(), l:module, a:capture ? 0 : 1, 'compact'])
  let l:data = get(l:reply, 'result', v:null)
  if type(l:data) != v:t_dict || !has_key(l:data, 'current') || has_key(l:data.current, 'error')
    let l:reason = type(l:data) == v:t_dict ? get(get(l:data, 'current', l:data), 'error', 'no design')
          \ : get(l:reply, 'error', 'requires C3 server')
    call cavim#ui#error('CvImpact ' . l:module . ': ' . l:reason)
    return
  endif
  let l:key = string([l:data.project, l:module])
  let l:current = cavim#impact#grouped(l:data.current)
  let l:total = 0
  for l:g in l:current.groups
    let l:total += len(l:g.paths)
  endfor
  if a:capture
    if l:current.partial || !l:total
      call cavim#ui#warn('CvImpact: baseline unchanged (' . (has_key(l:current, 'stopped')
            \ ? 'stopped ' . l:current.stopped : 'partial design or no instances') . ')')
      return
    endif
    let s:baselines[l:key] = l:current
    call cavim#ui#echo(printf('CvImpact %s: baseline saved for %d instances', l:module, l:total), 'None')
    return
  endif
  let l:base = get(s:baselines, l:key, get(l:data, 'disk', {}))
  let l:mode = has_key(s:baselines, l:key) ? 'snapshot' : empty(l:base) ? 'current' : 'disk'
  if has_key(l:base, 'error') || (l:mode !=# 'snapshot' && has_key(l:data, 'baseline_error'))
    let l:base = {}
    let l:mode = 'current, baseline unavailable'
    let l:current.partial = 1
  elseif l:mode ==# 'disk'
    call cavim#impact#grouped(l:base)
  endif
  let l:r = s:report(l:current, l:base)
  let l:title = printf('CvImpact %s [%s] %d/%d instances affected', l:module, l:mode, len(l:r.paths), l:total)
        \ . (l:r.absent ? printf(', %d absent paths', l:r.absent) : '')
  " Of a module that is not in use: where the text has it.
  let l:left = get(l:current, 'left', [])
  if !empty(l:left)
    let l:why = uniq(sort(map(copy(l:left), 'cavim#impact#unused(v:val.why)')))
    let l:title .= printf(', %d not elaborated (%s)', l:current.leftCount, len(l:why) == 1 ? l:why[0] : 'see the list')
    let l:r.items += map(copy(l:left), {_, i -> {'filename': cavim#lsp#fname_from_uri(i.uri), 'lnum': i.line,
          \ 'text': i.name . '  NOT ELABORATED  ' . cavim#impact#unused(i.why)}})
  endif
  let l:title .= l:r.partial ? ' [partial]' : ''
  let l:elsewhere = !a:0 && l:total && empty(l:left) ? s:elsewhere(l:module) : ''
  let l:title .= l:r.partial ? '' : l:elsewhere
  call setloclist(0, [], ' ', {'title': l:title, 'items': l:r.items,
        \ 'context': {'source': 'CvImpact', 'module': l:module, 'mode': l:mode, 'total': l:total,
        \ 'affected': sort(keys(l:r.paths)), 'partial': l:r.partial}})
  if empty(l:r.items)
    lclose
  else
    let l:source = win_getid()
    " Vim 9.1's EditorConfig BufNew handler expands <afile> on anonymous
    " location-list buffers (E495). Keep normal filetype and window events.
    let l:ignore = &eventignore
    try
      set eventignore+=BufNew
      silent execute 'botright ' . min([12, len(l:r.items)]) . 'lopen'
    finally
      let &eventignore = l:ignore
    endtry
    call win_gotoid(l:source)
  endif
  if !a:0 && !l:total && empty(l:r.items) && !l:r.partial
    let l:title = printf('CvImpact %s: nothing instantiates it%s', l:module, cavim#profile#where())
  endif
  if a:0
    " Against the old file an updated instance still counts as affected: the list says
    " so, the message only what was done.
    let l:open = l:mode ==# 'disk' ? s:unsaved(l:module) : ''
    let l:title = a:1 . (empty(l:open) || l:r.partial ? l:title : l:open . ' is not saved yet')
  endif
  let l:left = get(a:000, 1, l:r.partial ? l:elsewhere : '')
  if l:r.partial
    let l:why = cavim#impact#why(l:current.partial ? l:current : l:base)
    call cavim#ui#warn(l:title . ': ' . l:why . l:left, (a:0 ? a:1 : 'CvImpact ' . l:module . ': ') . l:why)
  elseif !empty(l:left)
    " Where the ones are that need a hand, before the counts of CvImpact.
    call cavim#ui#warn(l:title . l:left, a:1 . substitute(l:left[2:], ' ([^)]*)', '', ''))
  else
    call cavim#ui#echo(l:title, 'None')
  endif
endfunction

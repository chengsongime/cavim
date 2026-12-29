" C6. The selectable unit is a written instance, not an elaborated copy.
" The original project snapshot and a private proposed snapshot must agree
" about every path before the common WorkspaceEdit preflight can run.
function! s:scan(args) abort
  for l:b in getbufinfo({'bufmodified': 1, 'bufloaded': 1})
    if cavim#lsp#is_attached(l:b.bufnr)
      call listener_flush(l:b.bufnr)
    endif
  endfor
  let l:r = cavim#lsp#execute('lazyverilog.instanceUpdates', a:args + ['compact'])
  if type(get(l:r, 'result', v:null)) == v:t_dict && get(l:r.result, 'error', '') ==# 'invalid update snapshot'
    " An older server.
    let l:r = cavim#lsp#execute('lazyverilog.instanceUpdates', a:args)
  endif
  let l:data = get(l:r, 'result', v:null)
  if type(l:data) != v:t_dict
    throw 'CvUpdate: ' . get(l:r, 'error', 'requires C6 server')
  endif
  let l:scan = get(l:data, 'current', l:data)
  if has_key(l:scan, 'error')
    throw 'CvUpdate: ' . l:scan.error
  endif
  if get(l:scan, 'partial', 1)
    throw 'CvUpdate: ' . cavim#impact#why(l:scan) . ', nothing changed'
  endif
  " Errors that hide no instance of the module do not stop an update, unless it
  " makes one itself.
  let l:errors = get(l:scan, 'errors', 0)
  if len(a:args) == 2
    let s:errors = l:errors
    let s:note = !l:errors ? [] : [printf('note: %d error(s) in the design, %s; first: %s', l:errors,
          \ get({'error': 'the instances of ' . a:args[1] . ' that they may hide are taken from the text',
          \ 'file': 'an instance of ' . a:args[1] . ' in the missing file is not updated'},
          \ get(l:scan, 'doubt', ''), 'no instance of ' . a:args[1] . ' depends on them'), cavim#impact#where(l:scan.firstError))]
    if has_key(l:scan, 'missing')
      let s:note += [printf('note: %d file(s) of the filelist not found, an instance in one is not updated; first: %s',
            \ l:scan.missing.count, fnamemodify(l:scan.missing.file, ':~:.'))]
    endif
    let s:note += s:from_text(l:scan)
    let s:left = s:left_out(l:scan)
    let s:note += s:left
    let s:note += s:connected(cavim#impact#grouped(l:scan))
  elseif l:errors > s:errors
    throw printf('CvUpdate: proposed edit makes %d new error(s), nothing changed', l:errors - s:errors)
  endif
  return cavim#impact#grouped(l:scan)
endfunction

" The instances of a scan that need an update.  Asked several times for the same
" one, which nothing changes; a design has thousands of instances.
let s:known = []
function! s:updates(scan) abort
  if empty(s:known) || s:known[0] isnot a:scan
    let s:known = [a:scan, cavim#impact#updates(a:scan)]
  endif
  return s:known[1]
endfunction

function! s:from_text(scan) abort
  if !has_key(a:scan, 'fromText')
    return []
  endif
  return [printf('note: %d instance(s) taken from the text, not elaborated: %s',
        \ a:scan.fromText.count, cavim#impact#unused(a:scan.fromText.why))]
endfunction

" Of the instances with a `.*`, those that have all ports.
function! s:connected(scan) abort
  let l:active = s:updates(a:scan)
  let l:n = 0
  for l:g in filter(copy(a:scan.groups), 's:by_name(v:val)')
    let l:n += len(filter(copy(l:g.paths), '!has_key(l:active, v:val)'))
  endfor
  return l:n ? [printf('note: no edit for %d instance(s): .* connects the signals with the names of the ports', l:n)] : []
endfunction

" The instances in the text that an update leaves as they are, a line for each.
function! s:left_out(scan) abort
  let l:lines = map(copy(get(a:scan, 'left', [])), {_, i -> printf('note: not updated, %s: %s:%d  %s', cavim#impact#unused(i.why),
        \ fnamemodify(cavim#lsp#fname_from_uri(i.uri), ':~:.'), i.line, i.name)})
  let l:more = get(a:scan, 'leftCount', 0) - len(l:lines)
  return l:lines + (l:more > 0 ? [printf('note: and %d more', l:more)] : [])
endfunction

" The same for the last message: how many, and where the first one is.
function! s:left_short(scan) abort
  let l:left = get(a:scan, 'left', [])
  if empty(l:left)
    return ''
  endif
  let l:why = uniq(sort(map(copy(l:left), 'cavim#impact#unused(v:val.why)')))
  let l:n = get(a:scan, 'leftCount', len(l:left))
  return printf('. %d instance(s) not updated, %s: %s:%d%s', l:n, len(l:why) == 1 ? l:why[0] : 'switched off',
        \ fnamemodify(cavim#lsp#fname_from_uri(l:left[0].uri), ':~:.'), l:left[0].line,
        \ l:n > 1 ? printf(' and %d more', l:n - 1) : '')
endfunction

" Why there is nothing to update.
function! s:nothing(module, scan) abort
  let l:lines = map(copy(s:left), 'substitute(v:val, "^note: ", "", "")')
  if !empty(l:lines)
    return ['no automatic changes for ' . a:module] + l:lines
  endif
  let l:active = s:updates(a:scan)
  if !empty(l:active)
    return ['no automatic changes for ' . a:module . ', see above']
  endif
  let l:n = get(a:scan, 'complete', 0)
  for l:g in a:scan.groups
    let l:n += len(l:g.paths)
  endfor
  let l:off = s:off_ports(a:scan)
  if !empty(l:off)
    return [l:off . '. No other changes for ' . a:module]
  endif
  return [l:n ? printf('no automatic changes for %s: its %d instance(s) have all ports%s', a:module, l:n,
        \ len(filter(copy(a:scan.groups), 's:by_name(v:val)')) ? ', by .* where it is written' : '')
        \ : printf('no automatic changes for %s: no file of the project has an instance of it', a:module)]
endfunction

" The ports in branches of the module that are off now and that an instance does not
" name: the first ones, and at how many more places.
function! s:off_ports(scan) abort
  let [l:first, l:more, l:files, l:seen] = ['', 0, {}, {}]
  let l:names = filter(copy(get(s:header, 'names', [])), {_, name -> get(s:header.ports, name, []) !=# [[]] && s:unsettled(cavim#inst#under(s:header, name, []), 0)})
  for l:i in empty(l:names) ? [] : a:scan.groups
    let l:site = get(l:i, 'site', 0)
    if type(l:site) != v:t_dict || has_key(l:seen, l:i.uri . string(l:site.open)) || s:by_name(l:i) || !empty(s:unnamed(l:i))
      continue
    endif
    let l:seen[l:i.uri . string(l:site.open)] = 1
    let l:path = cavim#lsp#fname_from_uri(l:i.uri)
    if !has_key(l:files, l:path)
      let l:files[l:path] = {'before': s:lines(l:path)}
    endif
    let l:f = l:files[l:path]
    let l:ports = map(copy(l:i.ports), 'v:val.name')
    let l:body = l:site.close[0] < len(l:f.before) ? s:slice(l:f, l:site.open, l:site.close) : ''
    let l:off = empty(l:body) ? [] : filter(copy(l:names), 'index(l:ports, v:val) < 0 && !s:named(l:body, v:val)')
    let l:groups = cavim#inst#by_condition(s:header, l:off, empty(l:off) ? [] : s:place(l:f, l:site.start))
    let l:more += !empty(l:first) && !empty(l:groups)
    if empty(l:first) && !empty(l:groups)
      let [l:under, l:off] = l:groups[0]
      let l:first = printf('%s %s under %s in the module, off now, and not connected at %s:%d', cavim#inst#names(l:off),
            \ len(l:off) > 1 ? 'are' : 'is', s:condition(l:under), fnamemodify(l:path, ':~:.'), l:i.line)
    endif
  endfor
  return empty(l:first) ? '' : l:first . (l:more ? printf(' and %d more', l:more) : '') . ': connect by hand under the same condition'
endfunction

" The place of [line, byte] in a file, see cavim#inst#place_at().
function! s:place(f, at) abort
  if !has_key(a:f, 'places')
    let a:f.places = cavim#inst#places(a:f.before)
  endif
  return cavim#inst#place_at(a:f.places, a:at[0], a:at[1])
endfunction

" Whether the text of a list has a connection of port name, also in a branch that is
" off or commented out; not `req.name` in a connection.
function! s:named(body, name) abort
  return a:body =~# '\%(^\|[^[:alnum:]_$\])]\)\.\s*' . (a:name =~# '^\h[[:alnum:]_$]*$' ? '\\\=' . escape(a:name, '$') . '\>'
        \ : '\V\\' . escape(a:name, '\') . '\m\_s')
endfunction

" Why the connections or parameters of an instance have no names to match.
function! s:unnamed(inst) abort
  let l:kinds = map(filter(copy(a:inst.bindings), 'empty(v:val.name)'), 'v:val.kind')
  if index(l:kinds, 'open') >= 0 && index(l:kinds, 'ordered') < 0
        \ && !empty(filter(copy(a:inst.bindings), '!empty(v:val.name)'))
    return 'a comma too many in the connections'
  endif
  return index(l:kinds, 'ordered') >= 0 || index(l:kinds, 'open') >= 0 ? 'connected by position'
        \ : len(filter(copy(a:inst.overrides), 'empty(v:val.name)')) > len(a:inst.params) ? 'more parameters given by position than it has' : ''
endfunction

function! s:by_name(inst) abort
  return !empty(filter(copy(a:inst.bindings), 'v:val.kind ==# "wildcard"'))
endfunction

function! s:inst_name(inst) abort
  return substitute(matchstr(a:inst.path, '[^.]*$'), '\[.*', '', '')
endfunction

function! s:place_key(inst) abort
  return a:inst.uri . ' ' . a:inst.line . ' ' . s:inst_name(a:inst)
endfunction

" The places of the instances whose `site` is null, from their text: a
" connection that a macro writes is where the macro is used.  By s:place_key():
" a site, or {'reason': why there is none}.
function! s:places(insts) abort
  let l:names = {}
  for l:i in a:insts
    let l:names[l:i.uri] = get(l:names, l:i.uri, {})
    let l:names[l:i.uri][l:i.line . ' ' . s:inst_name(l:i)] = 1
  endfor
  let l:asked = map(items(l:names), '[v:val[0], keys(v:val[1])]')
  if empty(l:asked)
    return {}
  endif
  let l:args = []
  for [l:uri, l:items] in l:asked
    let l:args += [l:uri, join(l:items, "\n")]
  endfor
  let l:r = cavim#lsp#execute('lazyverilog.instanceSites', l:args)
  let l:files = l:r.ok && type(l:r.result) == v:t_dict ? get(l:r.result, 'files', []) : []
  let l:out = {}
  for l:n in range(min([len(l:files), len(l:asked)]))
    for l:k in range(len(l:files[l:n]))
      let l:out[l:asked[l:n][0] . ' ' . l:asked[l:n][1][l:k]] = l:files[l:n][l:k]
    endfor
  endfor
  return l:out
endfunction

" One place whose instances are left to the user.  A macro makes many at one
" line, each with a name of its own (`__buffer_ex`__LINE__`).
function! s:left_line(left) abort
  let l:copies = 0
  for l:n in values(a:left.names)
    let l:copies += l:n
  endfor
  let l:names = sort(keys(a:left.names))
  let l:macro = a:left.why =~# 'macro' ? s:macro_at(a:left.file, a:left.line) : ''
  return printf('%s:%d  %s%s: %s', fnamemodify(a:left.file, ':~:.'), a:left.line,
        \ len(l:names) == 1 ? l:names[0] : printf('%d instances (%s, ...)', len(l:names), l:names[0]),
        \ l:copies > len(l:names) ? ' (' . l:copies . ' copies)' : '',
        \ empty(l:macro) ? a:left.why : 'written by macro `' . l:macro . ', edit the macro')
endfunction

" The same places in a line for each reason, for the preview and the last message:
" the full list is printed before the menu, which hides it.
function! s:by_hand(left) abort
  let l:by_why = {}
  for l:one in a:left
    let l:r = get(l:by_why, l:one.why, {'count': 0, 'at': []})
    for l:n in values(l:one.names)
      let l:r.count += l:n
    endfor
    let l:r.at += [[l:one.file, l:one.line]]
    let l:by_why[l:one.why] = l:r
  endfor
  let l:out = []
  for l:why in sort(keys(l:by_why))
    let l:at = map(sort(l:by_why[l:why].at, {a, b -> a[0] ==# b[0] ? a[1] - b[1] : a[0] ># b[0] ? 1 : -1}),
          \ 'fnamemodify(v:val[0], ":~:.") . ":" . v:val[1]')
    call add(l:out, printf('%d instance(s) not updated, %s%s: %s%s', l:by_why[l:why].count, l:why,
          \ l:why ==# 'connected by position' ? ' (a port that is not the last one shifts their connections)' : '',
          \ join(l:at[: 2], ', '), len(l:at) > 3 ? printf(' and %d more', len(l:at) - 3) : ''))
  endfor
  return l:out
endfunction

" The macro whose text has line lnum of a file; '' for none.
function! s:macro_at(file, lnum) abort
  let l:lines = bufloaded(a:file) ? getbufline(bufnr(a:file), 1, a:lnum)
        \ : filereadable(a:file) ? readfile(a:file, '', a:lnum) : []
  let l:n = len(l:lines) - 1
  while l:n > 0 && l:lines[l:n - 1] =~# '\\\r\=$'
    let l:n -= 1
  endwhile
  return matchstr(get(l:lines, l:n, ''), '^\s*`define\s\+\zs\h[[:alnum:]_$]*')
endfunction

function! s:candidates(scan) abort
  let l:active = s:updates(a:scan)
  let l:by_site = {}
  let l:skipped = {}
  let l:places = s:places(filter(copy(a:scan.groups), 'type(get(v:val, "site", 0)) != v:t_dict && has_key(l:active, v:val.paths[0])'))
  for l:i in a:scan.groups
    let l:place = type(get(l:i, 'site', 0)) == v:t_dict ? l:i.site : get(l:places, s:place_key(l:i), {})
    let l:why = s:unnamed(l:i)
    if empty(l:why) && !has_key(l:place, 'open')
      let l:why = get(l:place, 'reason', 'written by a macro or an `include')
    endif
    if !empty(l:why)
      let l:off = len(filter(copy(l:i.paths), 'has_key(l:active, v:val)'))
      if l:off
        let l:file = cavim#lsp#fname_from_uri(l:i.uri)
        let l:k = printf('%s:%d  %s', fnamemodify(l:file, ':~:.'), l:i.line, l:why)
        let l:left = get(l:skipped, l:k, {'file': l:file, 'line': l:i.line, 'why': l:why, 'names': {}})
        let l:left.names[s:inst_name(l:i)] = get(l:left.names, s:inst_name(l:i), 0) + l:off
        let l:skipped[l:k] = l:left
      endif
      continue
    endif
    " The scan itself stays as the server gave it: s:verify() compares it.
    let l:i = extend(copy(l:i), {'site': l:place})
    let l:k = string([l:i.uri, l:i.site.open])
    if !has_key(l:by_site, l:k)
      let l:by_site[l:k] = {'inst': l:i, 'paths': [], 'copies': [], 'selected': 0}
    endif
    let l:g = l:by_site[l:k]
    let l:g.paths += l:i.paths
    call add(l:g.copies, l:i)
  endfor
  let s:hand = s:by_hand(values(l:skipped))
  if !empty(l:skipped)
    let s:note += map(copy(s:hand), '"note: " . v:val')
    let l:lines = map(sort(keys(l:skipped)), '"\n  " . s:left_line(l:skipped[v:val])')
    call cavim#ui#warn('CvUpdate: not updated, edit these by hand:' . join(l:lines[: 9], '')
          \ . (len(l:lines) > 10 ? printf("\n  ... and %d more", len(l:lines) - 10) : ''))
  endif
  let l:sites = filter(values(l:by_site), 'has_key(l:active, v:val.inst.path)')
  for l:g in l:sites
    call sort(l:g.paths)
  endfor
  return sort(l:sites, {a,b -> a.paths[0] ==# b.paths[0] ? 0 : a.paths[0] ># b.paths[0] ? 1 : -1})
endfunction

function! s:pick(sites) abort
  if len(a:sites) == 1
    " Nothing to choose; the preview asks.
    let a:sites[0].selected = 1
    return a:sites
  endif
  while 1
    let l:menu = ['Preview selection', 'Select all', 'Clear selection']
    for l:g in a:sites
      call add(l:menu, (l:g.selected ? '[x] ' : '[ ] ') . l:g.paths[0]
            \ . (len(l:g.paths) > 1 ? printf(' (+%d shared)', len(l:g.paths)-1) : ''))
    endfor
    let l:i = cavim#ui#select(l:menu, 'CvUpdate: toggle instances, then Preview selection')
    if l:i < 0
      return []
    elseif !l:i
      return filter(copy(a:sites), 'v:val.selected')
    elseif l:i <= 2
      for l:g in a:sites
        let l:g.selected = l:i == 1
      endfor
    else
      let a:sites[l:i-3].selected = !a:sites[l:i-3].selected
    endif
  endwhile
endfunction

function! s:file(uri) abort
  let l:path = cavim#lsp#fname_from_uri(a:uri)
  let l:b = cavim#lsp#file_bufnr(l:path)
  let l:loaded = l:b > 0 && bufloaded(l:b)
  if !filereadable(l:path) || !filewritable(l:path)
        \ || (l:loaded && (!getbufvar(l:b,'&modifiable') || getbufvar(l:b,'&readonly')))
    throw 'CvUpdate: missing or read-only file ' . l:path
  endif
  let l:disk = cavim#lsp#file_lines(l:path)
  let l:lines = l:loaded ? s:lines(l:path) : l:disk
  return {'uri': a:uri, 'disk': l:disk, 'before': l:lines, 'edits': [], 'summary': [], 'guarded': {},
        \ 'wires': {}}
endfunction

function! s:lines(path) abort
  let l:b = cavim#lsp#file_bufnr(a:path)
  return l:b > 0 && bufloaded(l:b) ? getbufline(l:b, 1, '$') : cavim#lsp#file_lines(a:path)
endfunction

function! s:pos(f, at) abort
  let [l:n, l:c] = a:at
  if l:n < 0 || l:n >= len(a:f.before) || l:c < 0 || l:c > strlen(a:f.before[l:n])
    throw 'CvUpdate: invalid source position'
  endif
  return {'line': l:n, 'character': cavim#lsp#byte_to_col(a:f.before[l:n], l:c)}
endfunction

function! s:add(f, start, end, text) abort
  let l:r = {'start': s:pos(a:f, a:start), 'end': s:pos(a:f, a:end)}
  call add(a:f.edits, {'range': l:r, 'newText': a:text})
endfunction

" Puts a comma and text behind a connection, [start, end].  An escaped name (`.\reg `) goes
" on to the next blank, a comma right behind it would be part of it.
function! s:add_comma(f, span, text) abort
  let [l:n, l:c] = a:span[1]
  let l:comma = ','
  if s:slice(a:f, a:span[0], a:span[1]) =~# '^' . s:escaped_end
    let l:rest = strpart(a:f.before[l:n], l:c)
    let l:blank = l:rest =~# '^\s' && l:rest !~# '^\s/[/*]'
    let [l:c, l:comma] = l:blank ? [l:c + 1, ','] : [l:c, ' ,']
  endif
  call s:add(a:f, [l:n, l:c], [l:n, l:c], l:comma . a:text)
endfunction

function! s:slice(f, start, end) abort
  let l:lines = a:f.before[a:start[0] : a:end[0]]
  let l:lines[-1] = strpart(l:lines[-1], 0, a:end[1])
  let l:lines[0] = strpart(l:lines[0], a:start[1])
  return join(l:lines, "\n")
endfunction

" The short form `.\reg` at the end, without its blank.
let s:escaped_end = '\.\s*\\\S\+$'
" Conditional text, what is not code, and what decides how a list is read.
let s:guard = '`\%(ifn\=def\|elsif\|else\|endif\|include\)\>'
let s:skip = '\\[^[:space:]]\+\|"\%(\\.\|[^"\\]\)*"\|//[^\n]*\|/\*\_.\{-}\*/'
let s:directive = '\C`\%(ifn\=def\|elsif\)\s\+\h[[:alnum:]_$]*\|`else\>\|`endif\>\|[\x01\x02]'

" A list (connections or parameters) from its `(` to before its `)`, for s:read():
" [words, how often an `endif closes an `ifdef from above the list].  A word is
" text, a conditional directive, or \x01 and \x02 for translate_off and _on.  Escaped
" names are masked.
function! s:words(text) abort
  let l:text = substitute(a:text, s:skip, {m -> m[0] =~# '^\\' ? '\' . s:masked(m[0][1:]) : m[0] =~# '^"' ? 'x' : !cavim#inst#switches(m[0]) ? ' '
        \ : cavim#inst#left_out(m[0]) ? "\x01" : "\x02"}, 'g')
  let l:text = substitute(l:text, '^\_s*#\=\_s*(', '', '')
  let [l:words, l:at, l:open, l:above] = [[], 0, 0, 0]
  while 1
    let [l:word, l:from, l:to] = matchstrpos(l:text, s:directive, l:at)
    if l:from < 0
      return [add(l:words, strpart(l:text, l:at)), l:above]
    endif
    let l:words += [strpart(l:text, l:at, l:from - l:at), l:word]
    let l:open += (l:word =~# '^`if') - (l:word ==# '`endif')
    if l:open < 0
      let [l:open, l:above] = [0, l:above + 1]
    endif
    let l:at = l:to
  endwhile
endfunction

" The ways to read a list: with and without the translate_off regions, the list
" begun in another branch of an `ifdef above it, and its macros all defined, none,
" one, all but one.
function! s:readings(list) abort
  let [l:words, l:above] = a:list
  let l:names = uniq(sort(map(filter(copy(l:words), 'v:val =~# "^`\\%(if\\|elsif\\)"'), 'matchstr(v:val, "\\S*$")')))
  let l:sets = [[], l:names]
  for l:name in l:names
    let l:sets += [[l:name], filter(copy(l:names), 'v:val !=# l:name')]
  endfor
  let l:out = []
  for l:set in uniq(sort(l:sets))
    for l:other in range(l:above + 1)
      for l:region in index(l:words, "\x01") < 0 && index(l:words, "\x02") < 0 ? [1] : [1, 0]
        call add(l:out, {'defined': l:set, 'other': l:other, 'region': l:region})
      endfor
    endfor
  endfor
  return l:out
endfunction

" The characters of an escaped name that would count as brackets or commas.
function! s:masked(name) abort
  return substitute(a:name, '[^[:alnum:]_$]', '_', 'g')
endfunction

" The items of a list as one of its readings has them, without what is in brackets.
function! s:read(list, how) abort
  let [l:words, l:above] = a:list
  let l:open = repeat([[1, 1]], l:above)
  let [l:text, l:off, l:closed] = ['', 0, 0]
  for l:word in l:words
    if l:word ==# "\x01"
      let l:off = 1
    elseif l:word ==# "\x02"
      " Without a translate_off, the list began in the region.
      let l:text = l:off || a:how.region ? l:text : ''
      let l:off = 0
    elseif l:word =~# '^`ifn\=def\>'
      let l:is = (index(a:how.defined, matchstr(l:word, '\S*$')) >= 0) == (l:word =~# '^`ifdef')
      call add(l:open, [l:is, l:is])
    elseif l:word =~# '^`\%(else\|elsif\)\>'
      let l:is = !l:open[-1][1] && (l:word ==# '`else' || index(a:how.defined, matchstr(l:word, '\S*$')) >= 0)
      let l:open[-1] = [l:is, l:is || l:open[-1][1]]
    elseif l:word ==# '`endif'
      call remove(l:open, -1)
      if len(l:open) < l:above - l:closed
        let l:closed += 1
        let l:text = l:closed == a:how.other ? '' : l:text
      endif
    elseif (a:how.region || !l:off) && empty(filter(copy(l:open), '!v:val[0]'))
      let l:text .= l:word
    endif
  endfor
  let l:last = ''
  while l:last !=# l:text
    let l:last = l:text
    let l:text = substitute(l:text, '[([{][^][(){}]*[])}]', '', 'g')
  endwhile
  return split(l:text, ',', 1)
endfunction

" Whether a comma stands between any two items and nowhere else.
function! s:commas_fit(items) abort
  return len(a:items) == 1 && a:items[0] =~# '^\_s*$'
        \ || empty(filter(copy(a:items), 'v:val =~# "^\\_s*$" || v:val =~# "^\\_s*\\.\\_.*\\.\\s*[[:alpha:]_*\\\\]"'))
endfunction

" Whether the edits leave the list from start to end right in every reading that was
" right before, with the new connections in each.  A list with only one reading is
" checked by the server: s:verify().
function! s:stands(f, start, end, new) abort
  let l:list = s:slice(a:f, a:start, a:end)
  if l:list !~# s:guard && !cavim#inst#switches(l:list)
    return 1
  endif
  let [l:from, l:to] = [s:pos(a:f, a:start), s:pos(a:f, a:end)]
  let l:edits = []
  for l:e in deepcopy(a:f.edits)
    let l:r = l:e.range
    if (l:r.start.line > l:from.line || l:r.start.line == l:from.line && l:r.start.character >= l:from.character)
          \ && (l:r.end.line < l:to.line || l:r.end.line == l:to.line && l:r.end.character <= l:to.character)
      let l:r.start.line -= a:start[0]
      let l:r.end.line -= a:start[0]
      call add(l:edits, l:e)
    endif
  endfor
  let l:lines = a:f.before[a:start[0] : a:end[0]]
  let l:after = cavim#lsp#apply_text_edits_to_lines(l:lines, l:edits)
  let l:after[-1] = strpart(l:after[-1], 0, strlen(l:after[-1]) - strlen(l:lines[-1]) + a:end[1])
  let l:after[0] = strpart(l:after[0], a:start[1])
  let l:old = s:words(l:list)
  let l:now = s:words(join(l:after, "\n"))
  for l:how in s:readings(l:old)
    let l:items = s:read(l:now, l:how)
    let l:names = map(copy(l:items), 'matchstr(v:val, "^\\_s*\\.\\s*\\\\\\=\\zs[[:alnum:]_$]*")')
    if !empty(filter(copy(a:new), 'index(l:names, s:masked(v:val)) < 0'))
          \ || !s:commas_fit(l:items) && s:commas_fit(s:read(l:old, l:how))
      return 0
    endif
  endfor
  return 1
endfunction

" Retain stale expressions for review. Nested block comments cannot be
" wrapped in another block comment, so quote each physical line instead.
function! s:comment(text) abort
  if stridx(a:text, '*/') >= 0 || stridx(a:text, '/*') >= 0
    return "\n// CV stale: " . join(split(a:text, "\n", 1), "\n// ") . "\n"
  endif
  return '/* CV stale: ' . a:text . ' */'
endfunction

" The comma that goes with each item that goes, -1 for none: comma n stands behind
" item n.  The one behind the item, else the last one in front of it, if synthesis
" reads or leaves out both; else any, and s:stands() decides.
function! s:commas(f, first, spans, keep) abort
  let l:off = repeat([0], len(a:spans))
  if cavim#inst#switches(s:slice(a:f, a:first, a:spans[-1][0]))
    call map(l:off, 'cavim#inst#left_out(s:slice(a:f, a:first, a:spans[v:key][0]))')
  endif
  let l:out = repeat([-1], len(a:keep))
  for l:i in range(len(a:keep))
    if a:keep[l:i]
      continue
    endif
    let l:near = l:i + 1 < len(a:keep) ? [l:i] : []
    let l:n = l:i - 1
    while l:n >= 0 && index(l:out, l:n) >= 0 && !a:keep[l:n]
      let l:n -= 1
    endwhile
    let l:near += l:n >= 0 && index(l:out, l:n) < 0 ? [l:n] : []
    let l:same = filter(copy(l:near), 'l:off[2*v:val + 1] == l:off[2*l:i]')
    let l:out[l:i] = get(l:same, 0, get(l:near, 0, -1))
  endfor
  return l:out
endfunction

" Slang returns alternating node and comma spans. A comma goes with each node
" that goes. Never rebuild the surviving syntax.
function! s:clean(f, inst, param) abort
  let l:site = a:inst.site
  let l:written = a:param ? a:inst.overrides : a:inst.bindings
  let l:known = map(copy(a:param ? a:inst.params : a:inst.ports), 'v:val.name') + (a:param ? a:inst.stay_params : a:inst.stay)
  " One by position fits: see s:unnamed().
  let l:keep = map(copy(l:written), 'empty(v:val.name) || index(l:known, v:val.name) >= 0')
  let l:count = count(l:keep, 1)
  if l:count == len(l:written)
    return l:count
  endif
  let l:spans = a:param ? l:site.params : l:site.ports
  let l:first = a:param ? l:site.hash : l:site.open
  let l:end = a:param ? l:site.paramEnd : l:site.close
  let l:body = s:slice(a:f, l:first, l:end)
  if len(l:spans) != 2*len(l:written)-1 || l:body =~# s:guard
    throw 'CvUpdate: cannot remove a binding across conditional syntax at ' . a:inst.path
  endif
  for l:i in range(len(l:written))
    if !l:keep[l:i]
      call add(a:f.summary, '  - stale ' . (a:param ? 'parameter' : 'port') . ' .' . l:written[l:i].name)
    endif
  endfor
  if a:param && !l:count
    call s:add(a:f, l:first, l:end, s:comment(l:body))
    return 0
  endif
  let l:commas = s:commas(a:f, l:first, l:spans, l:keep)
  let l:gone = []
  for l:i in range(len(l:written))
    if l:keep[l:i]
      continue
    endif
    let [l:a, l:b] = l:spans[2*l:i]
    let l:n = l:commas[l:i]
    let l:comma = l:n < 0 ? [] : l:spans[2*l:n + 1]
    if l:n >= 0 && s:slice(a:f, l:comma[0], l:comma[1]) !=# ','
      throw 'CvUpdate: unexpected separator at ' . a:inst.path
    endif
    " One in front of it on its line goes with it.
    let l:lead = l:n == l:i - 1 && l:n >= 0 && l:comma[1][0] == l:a[0] && s:slice(a:f, l:comma[1], l:a) =~# '^\s*$'
    if s:drop(a:f, l:lead ? l:comma[0] : l:a, l:a, l:b, l:n == l:i ? l:comma : [],
          \ !l:i || !l:keep[l:i-1] ? 0 : index(l:keep, 1, l:i) >= 0 ? 1 : 2)
      if l:lead || l:n == l:i
        continue
      endif
    else
      let l:text = s:slice(a:f, l:a, l:b)
      if empty(l:text) || l:text =~# '`'
        throw 'CvUpdate: unsafe stale binding at ' . a:inst.path
      endif
      let l:lead = l:lead && strpart(a:f.before[l:a[0]], 0, l:comma[0][1]) =~# '^\s*$'
      call s:add(a:f, l:lead ? l:comma[0] : l:a, l:b, s:comment(l:text))
      if l:lead
        continue
      endif
    endif
    if !empty(l:comma)
      call s:add(a:f, l:comma[0], l:comma[1], '')
    endif
  endfor
  return l:count
endfunction

" An empty connection `.p ()` says nothing that is worth a comment: it goes with
" its comma, and with its line when it is alone there.  trim: whether the blanks
" before it are free, 2 when nothing follows that stays.  lead: where the comma in
" front of it on its line is, else where it starts.  0: not such a one.
function! s:drop(f, lead, start, end, comma, trim) abort
  if s:slice(a:f, a:start, a:end) !~# '^\.\s*\%(\h[[:alnum:]_$]*\|\\[^[:space:]]\+\s\)\_s*(\_s*)$'
        \ || (!empty(a:comma) && s:slice(a:f, a:comma[0], a:comma[1]) !=# ',')
    return 0
  endif
  let l:to = empty(a:comma) ? a:end : a:comma[1]
  let l:before = strpart(a:f.before[a:lead[0]], 0, a:lead[1])
  let l:after = strpart(a:f.before[l:to[0]], l:to[1])
  if l:after =~# '^\s*/[/*]' || (!empty(a:comma) && s:slice(a:f, a:end, a:comma[0]) !~# '^\_s*$')
    return 0
  elseif l:before =~# '^\s*$' && l:after =~# '^\s*$' && l:to[0] + 1 < len(a:f.before)
    call s:add(a:f, [a:lead[0], 0], [l:to[0] + 1, 0], '')
  else
    let l:from = a:trim && l:before =~# '\S' && (a:trim > 1 || l:after =~# '^\s*$')
          \ ? strlen(substitute(l:before, '\s*$', '', '')) : a:lead[1]
    " The blank that ends an escaped name stays.
    let l:from += l:from < strlen(l:before) && strpart(l:before, 0, l:from) =~# s:escaped_end
    call s:add(a:f, [a:lead[0], l:from], empty(a:comma) && l:before =~# '\S' ? l:to : [l:to[0], l:to[1] + strlen(matchstr(l:after, '^\s*'))], '')
  endif
  return 1
endfunction

" Follow an established group only when two simple mappings agree; else the name that
" AutoInst gives (`output` of the lazyverilog.toml), else instance and port.  An
" instance i_timer has its mark in front and the port, expired_o, behind: neither
" is part of a net's name.
function! s:wire_name(inst, port) abort
  let l:role = matchstr(a:port, '^.*\ze_[^_]\+$')
  let l:prefixes = []
  if !empty(l:role)
    for l:p in a:inst.ports
      if stridx(l:p.name, l:role . '_') != 0 || !has_key(l:p, 'actual')
        continue
      endif
      let l:expr = l:p.actual.expr
      let l:suffix = strpart(l:p.name, strlen(l:role))
      if l:expr !~# '^\h\w*$'
        continue
      endif
      if strlen(l:expr) <= strlen(l:suffix) || l:expr[-strlen(l:suffix):] !=# l:suffix
        let l:prefixes = []
        break
      endif
      call add(l:prefixes, strpart(l:expr, 0, strlen(l:expr)-strlen(l:suffix)))
    endfor
  endif
  if len(l:prefixes) >= 2 && len(uniq(sort(l:prefixes))) == 1
    return l:prefixes[0] . strpart(a:port, strlen(l:role))
  endif
  let l:name = cavim#names#plain(a:inst.site.name)
  let l:text = cavim#toml#value(cavim#lsp#fname_from_uri(a:inst.uri), 'autoinst', 'output')
  if !empty(l:text) && l:text !=# '{port}'
    for [l:key, l:value] in items({'port': a:port, 'inst': l:name, 'module': cavim#names#plain(a:inst.module),
          \ 'inst_short': tolower(substitute(l:name, '\C^[uU]_', '', ''))})
      let l:text = substitute(l:text, '{' . l:key . '}', l:value, 'g')
    endfor
    return l:text
  endif
  return l:name =~# '^i_\w' ? l:name[2:] . '_' . substitute(a:port, '\C\w\zs_o$', '', '') : tolower(l:name) . '_' . a:port
endfunction

" Whether the lines read a signal that nothing declares: every place of the name is
" plainly a use (assign, an assignment, a condition, a connection), none may be its
" declaration.
function! s:used_undeclared(lines, name) abort
  let l:found = 0
  for l:text in a:lines
    let l:text = substitute(l:text, '//.*', '', '')
    let l:at = match(l:text, '\C\%(^\|[^[:alnum:]_$.]\)\zs' . a:name . '\>')
    if l:at < 0
      continue
    endif
    if strpart(l:text, 0, l:at) !~# '^\s*\%(assign\s[^=]*=\|\.\h\w*\s*(\|\%(end\s\+\)\=\%(else\s\+\)\=if\s*(\|case\s*(\|\h[[:alnum:]_.]*\s*\%(\[[^]]*\]\s*\)*<\==\)'
      return 0
    endif
    let l:found = 1
  endfor
  return l:found
endfunction

" The width of a new wire for port `n`, declared in line `line`, in the parent's
" parameters when all copies of the instance agree on that text.
function! s:range(copies, n, line) abort
  let l:out = {}
  for l:c in a:copies
    let l:p = l:c.ports[a:n]
    let l:r = cavim#group#range([{'port': l:p, 'ranges': get(get(l:c, 'ranges', {}), l:p.name, [])}], [0], 0, a:line)
    if empty(l:out)
      let l:out = l:r
    elseif l:out.text !=# l:r.text || l:out.fixed != l:r.fixed
      return {'text': l:p.range, 'fixed': 1}
    endif
  endfor
  return l:out
endfunction

" The first of the comment lines right above line n (0-based), or n: a declaration
" does not go between an instance and what is written about it.  A comment that ends
" a region (translate_on, lint_on) is about the code above it.
function! s:comment_top(lines, n) abort
  let l:top = a:n
  while l:top > 0
    let l:n = l:top - 1
    if cavim#inst#switches(a:lines[l:n]) || a:lines[l:n] =~? '\%(lint\|coverage\)[_ ]on\>'
      break
    elseif a:lines[l:n] =~# '\*/\s*$'
      while l:n > 0 && a:lines[l:n] !~# '/\*'
        let l:n -= 1
      endwhile
      if a:lines[l:n] !~# '^\s*/\*'
        break
      endif
    elseif a:lines[l:n] !~# '^\s*//'
      break
    endif
    let l:top = l:n
  endwhile
  return l:top
endfunction

" How many `ifdef are open behind text, those from above it not counted.
function! s:conditions(text) abort
  let l:open = 0
  for l:line in split(a:text, "\n")
    let l:open = max([0, l:open + (l:line =~# '\C^\s*`ifn\=def\>') - (l:line =~# '\C^\s*`endif\>')])
  endfor
  return l:open
endfunction

" Whether the end of the list body is there in every configuration: no conditional
" text is open at last (an offset), and none follows.
function! s:end_stands(body, last) abort
  return !s:conditions(strpart(a:body, 0, a:last)) && strpart(a:body, a:last) !~# s:guard
endfunction

" The line for a declaration above line n, outside of as many `ifdef as the instance
" there closes.
function! s:above(f, n, closes) abort
  let [l:n, l:closes, l:open] = [a:n, a:closes, 0]
  while l:closes > 0 && l:n > 0
    let l:n -= 1
    let l:open += (a:f.before[l:n] =~# '\C^\s*`endif\>') - (a:f.before[l:n] =~# '\C^\s*`ifn\=def\>')
    if l:open < 0
      let l:open = 0
      let l:closes -= 1
    endif
  endwhile
  return s:comment_top(a:f.before, l:n)
endfunction

" Whether synthesis reads what is written behind end in the list that opens at open,
" at once or behind the comment there.
function! s:synthesized(f, open, end) abort
  let l:rest = strpart(a:f.before[a:end[0]], a:end[1])
  return !cavim#inst#left_out(s:slice(a:f, a:open, a:end)) && !(l:rest =~# '^\s*/[/*]' && cavim#inst#switches(l:rest))
endfunction

" Puts text in at a place where a removal can start.
function! s:put(f, at, text) abort
  let l:at = s:pos(a:f, a:at)
  for l:e in a:f.edits
    if l:e.range.start ==# l:at
      let l:e.newText = l:e.range.end ==# l:at ? l:e.newText . a:text : a:text . l:e.newText
      return
    endif
  endfor
  call s:add(a:f, a:at, a:at, a:text)
endfunction

" Puts the new connections behind the last comma that is written out, stays, and is
" there in every configuration and in synthesis.  0: there is none.
function! s:behind_comma(f, site, new, indent, macro) abort
  let l:body = s:slice(a:f, a:site.open, a:site.close)
  let l:above = s:words(l:body)[1]
  for l:n in reverse(range(max([0, len(a:macro) - 1])))
    let [l:a, l:end] = a:site.ports[2*l:n + 1]
    let l:head = s:slice(a:f, a:site.open, l:end)
    if a:macro[l:n] || s:slice(a:f, l:a, l:end) !=# ',' || !s:synthesized(a:f, a:site.open, l:end)
          \ || s:conditions(l:head) || s:words(l:head)[1] < l:above
          \ || !empty(filter(copy(a:f.edits), 'v:val.range.start ==# s:pos(a:f, l:a)'))
      continue
    endif
    let l:rest = strpart(a:f.before[l:end[0]], l:end[1])
    if l:rest =~# '^\s*\%(//.*\|/\*.*\*/\s*\)\=$'
      call s:put(a:f, [l:end[0], strlen(a:f.before[l:end[0]])], a:indent . join(a:new, ',' . a:indent) . ',')
    else
      call s:put(a:f, l:end, ' ' . join(a:new, ', ') . ',')
    endif
    return 1
  endfor
  return 0
endfunction

" Writes the new connections of an instance at the last place, the first or behind a
" comma of its list.  kept: how many of the old ones stay.  0: no such place.
function! s:add_ports(f, inst, new, kept, way) abort
  let l:s = a:inst.site
  let l:line = a:f.before[l:s.open[0]]
  let l:body = s:slice(a:f, l:s.open, l:s.close)
  let l:ports = map(copy(a:inst.ports), 'v:val.name') + a:inst.stay
  " A macro can write something else, or nothing, in another configuration.
  " New ports go next to a connection that is written out.
  let l:macro = map(range(0, len(l:s.ports) - 1, 2), 's:slice(a:f, l:s.ports[v:val][0], l:s.ports[v:val][1]) !~# "^\\."')
  let l:base = matchstr(l:line, '^\s*')
  let [l:item_indent, l:width] = s:binding_layout(a:f, l:s, l:base . '    ')
  let l:new = map(copy(a:new), 's:pad_binding(v:val, l:width)')
  let l:indent = "\n" . l:item_indent
  if a:way ==# 'comma'
    return s:behind_comma(a:f, l:s, l:new, l:indent, l:macro)
  elseif a:way ==# 'first'
    let l:front = empty(l:s.ports) ? l:body : s:slice(a:f, l:s.open, l:s.ports[0][0])
    if l:front =~# '`include\>' || get(l:macro, 0, 0) || (l:front =~# s:guard && index(l:macro, 1) >= 0)
      return 0
    endif
    let l:at = [l:s.open[0], l:s.open[1]+1]
    let l:text = l:indent . join(l:new, ',' . l:indent) . (a:kept ? ',' : '')
    if strpart(l:line, l:at[1]) =~# '\S'
      let l:text .= a:kept ? l:indent : "\n" . l:base
    endif
    call s:put(a:f, l:at, l:text)
    return 1
  endif
  " After the last binding, the comma before its comment (#7), when it stays and is
  " there in every configuration and in synthesis.
  let l:last = len(a:inst.bindings) - 1
  while l:last >= 0 && !empty(a:inst.bindings[l:last].name) && index(l:ports, a:inst.bindings[l:last].name) < 0
    let l:last -= 1
  endwhile
  let l:plain = l:last >= 0 && l:last == len(a:inst.bindings) - 1 && !empty(l:s.ports)
        \ && s:end_stands(l:body, strlen(s:slice(a:f, l:s.open, l:s.ports[-1][0]))) && s:synthesized(a:f, l:s.open, l:s.ports[-1][1])
  if l:plain && a:kept == len(a:inst.bindings) && l:macro[-1] && l:body !~# s:guard
        \ && s:behind_comma(a:f, l:s, l:new, l:indent, l:macro)
    return 1
  endif
  if l:plain && !l:macro[-1]
    let l:end = l:s.ports[-1][1]
    let l:rest = strpart(a:f.before[l:end[0]], l:end[1])
    if l:rest =~# '^\s*\%(//.*\|/\*.*\*/\s*\)\=$' && l:end[0] < l:s.close[0]
      call s:add_comma(a:f, l:s.ports[-1], '')
      let l:eol = [l:end[0], strlen(a:f.before[l:end[0]])]
      call s:add(a:f, l:eol, l:eol, l:indent . join(l:new, ',' . l:indent))
      return 1
    elseif l:end[0] == l:s.close[0] && strpart(a:f.before[l:end[0]], l:end[1], l:s.close[1] - l:end[1]) =~# '^\s*$'
      " A one-line instance stays on one line.
      call s:add_comma(a:f, l:s.ports[-1], l:s.open[0] == l:s.close[0]
            \ ? ' ' . join(l:new, ', ') : l:indent . join(l:new, ',' . l:indent))
      return 1
    endif
  endif
  if l:last >= 0 && l:last < len(a:inst.bindings) - 1 && len(l:s.ports) == 2*len(a:inst.bindings) - 1 && !l:macro[l:last]
    " The last ones go: behind the last that stays, which keeps its comma.
    let [l:a, l:end] = l:s.ports[2*l:last + 1]
    if s:synthesized(a:f, l:s.open, l:end) && strpart(a:f.before[l:end[0]], l:end[1]) =~# '^\s*\%(//.*\|/\*.*\*/\s*\)\=$'
      call filter(a:f.edits, 'v:val.range.start !=# s:pos(a:f, l:a)')
      let l:eol = [l:end[0], strlen(a:f.before[l:end[0]])]
      call s:add(a:f, l:eol, l:eol, l:indent . join(l:new, ',' . l:indent))
      return 1
    endif
  endif
  return 0
endfunction

" What the module has port name under that the instance is not under; a:1: parameter.
function! s:under(f, inst, name, ...) abort
  let l:header = get(a:000, 0, 0) ? get(s:header, 'params', {}) : s:header
  let l:under = cavim#inst#under(l:header, a:name, [])
  return empty(l:under.text) ? l:under : cavim#inst#under(l:header, a:name, s:place(a:f, a:inst.site.start))
endfunction

" Whether a port or parameter of the module has a condition that is left to the user, from
" what s:under() says; now: 2 when the module has it now, 0 when not.  Not when it only is
" what the file of the module always settles itself (`define A above `ifdef A): that macro
" may not be defined at the instance.
function! s:unsettled(under, now) abort
  return !empty(a:under.put) || !empty(a:under.text) && a:under.there != a:now
endfunction

function! s:condition(under) abort
  return empty(a:under.put) ? a:under.text : a:under.put
endfunction

" What the update does not see to in these ports (`#name`: parameters): s:verify() does
" not count them.
function! s:guard_port(f, group, names) abort
  for l:path in empty(a:names) ? [] : a:group.paths
    let a:f.guarded[l:path] = get(a:f.guarded, l:path, []) + a:names
  endfor
endfunction

" Whether AutoInst puts the missing ports in names into the `ifdef they need: beside
" connections on lines of their own, one of them always there, and none that has the
" same condition in the module and is written without it, which it follows.  With one
" that the module does not have now it writes nothing.
function! s:autoinst_writes(f, inst, under, names) abort
  let l:s = a:inst.site
  if a:under.hand || !empty(a:inst.stay) || s:by_name(a:inst) || l:s.open[0] == l:s.close[0]
        \ || len(l:s.ports) != 2*len(a:inst.bindings) - 1
    return 0
  endif
  let l:here = s:place(a:f, l:s.start)
  let l:list = s:slice(a:f, l:s.start, l:s.close)
  let l:places = l:list =~# s:guard || cavim#inst#switches(l:list)
        \ ? map(range(len(a:inst.bindings)), 's:place(a:f, l:s.ports[2*v:val][0])') : repeat([l:here], len(a:inst.bindings))
  let l:ports = map(copy(a:inst.ports), 'v:val.name')
  " (Without one before them they go in front of the next one.)
  let l:before = {}
  for l:name in index(l:ports, a:names[0]) > 0 ? l:ports[: index(l:ports, a:names[0]) - 1] : []
    let l:before[l:name] = 1
  endfor
  let l:front = match(map(copy(a:inst.bindings), {n, b -> l:places[n] ==# l:here && has_key(l:before, b.name)}), 1) < 0
  for l:n in range(len(l:places))
    let [l:from, l:to] = l:s.ports[2*l:n]
    let l:rest = strpart(a:f.before[l:to[0]], l:to[1])
    if l:rest !~# '^\s*,\=\s*\%(//.*\|/\*.\{-}\*/\s*\)\=\r\=$' && !(l:to[0] == l:s.close[0] && l:rest =~# '^\s*)')
          \ || l:front && strpart(a:f.before[l:from[0]], 0, l:from[1]) =~# '\S'
      return 0
    endif
  endfor
  return index(l:places, l:here) >= 0 && empty(filter(copy(a:inst.bindings), {n, b -> get(s:header.ports, b.name, []) !=# [[]]
        \ && s:under(a:f, a:inst, b.name).text ==# a:under.text && !empty(cavim#inst#under(s:header, b.name, l:places[n]).text)}))
endfunction

function! s:brought(under) abort
  return a:under.made && !a:under.doubt ? ', from a macro or an `include' : ''
endfunction

function! s:stays(names, under, what) abort
  let l:many = len(a:names) > 1
  return printf(a:under.made ? '%s %s: the module may have %s under %s' . s:brought(a:under) . ', look there'
        \ : '%s %s: the module has %s under %s, put the ' . a:what . ' under the same `ifdef by hand',
        \ cavim#inst#names(a:names), l:many ? 'stay' : 'stays', l:many ? 'them' : 'it', s:condition(a:under))
endfunction

function! s:not_written(names, under, autoinst) abort
  let l:many = len(a:names) > 1
  return printf('%s %s under %s in the module%s', cavim#inst#names(a:names), a:under.made ? 'may be' : l:many ? 'are' : 'is', s:condition(a:under),
        \ a:autoinst ? printf(': AutoInst (:cvaction) writes %s with the `ifdef', l:many ? 'them' : 'it')
        \ : s:brought(a:under) . printf(': connect %s by hand under the same condition', l:many ? 'them' : 'it'))
endfunction

" What an update of one instance needs, or why this one is left to the user.
function! s:update_site(f, group, wires) abort
  let l:i = a:group.inst
  let l:s = l:i.site
  let l:line = a:f.before[l:s.open[0]]
  if strpart(l:line, l:s.open[1], 1) !=# '(' || strpart(a:f.before[l:s.close[0]], l:s.close[1], 1) !=# ')'
    throw 'CvUpdate: stale instance location ' . l:i.path
  endif
  call add(a:f.summary, printf('%d  %s', l:i.line, a:group.paths[0]) . (s:by_name(l:i) ? '  (has .*: written beside it)' : ''))
  for l:extra in a:group.paths[1:]
    call add(a:f.summary, '  shared: ' . l:extra)
  endfor
  let l:old = map(copy(l:i.bindings), 'v:val.name')
  let l:ports = map(copy(l:i.ports), 'v:val.name')
  let l:params = map(copy(l:i.params), 'v:val.name')
  for l:other in a:group.copies
    if map(copy(l:other.ports), 'v:val.name') !=# l:ports || map(copy(l:other.params), 'v:val.name') !=# l:params
      throw 'CvUpdate: incompatible shared interfaces at ' . l:i.path
    endif
  endfor
  " Connections of ports that a branch of the module has which is off now.
  let l:i.stay = filter(copy(l:old), '!empty(v:val) && index(l:ports, v:val) < 0 && s:unsettled(s:under(a:f, l:i, v:val), 0)')
  let l:notes = map(cavim#inst#by_condition(s:header, l:i.stay, empty(l:i.stay) ? [] : s:place(a:f, l:s.start)), 's:stays(v:val[1], v:val[0], "connection")')
  " The same for values of parameters.
  let l:i.stay_params = filter(map(copy(l:i.overrides), 'v:val.name'),
        \ '!empty(v:val) && index(l:params, v:val) < 0 && s:unsettled(s:under(a:f, l:i, v:val, 1), 0)')
  let l:notes += map(cavim#inst#by_condition(get(s:header, 'params', {}), l:i.stay_params, empty(l:i.stay_params) ? [] : s:place(a:f, l:s.start)),
        \ 's:stays(v:val[1], v:val[0], "value")')
  let l:open = []
  if s:clean(a:f, l:i, 1) && !empty(a:f.edits)
        \ && !s:stands(a:f, l:s.hash, [l:s.paramEnd[0], l:s.paramEnd[1] - 1], [])
    throw 'CvUpdate: cannot remove a parameter next to a translate_off region at ' . l:i.path
  endif
  let l:kept = s:clean(a:f, l:i, 0)
  let l:body = s:slice(a:f, l:s.open, l:s.close)
  let [l:new, l:style] = [[], {}]
  let l:names = []
  let l:decls = []
  let l:indent = matchstr(a:f.before[l:s.start[0]], '^\s*')
  let l:closes = s:slice(a:f, l:s.start, l:s.close)
  let l:closes = l:closes =~# '`endif\>' ? s:words(l:closes)[1] : 0
  " Where the wires go; a localparam below that place has no name there yet.
  let l:at = l:s.start[1] == strlen(l:indent) || l:closes ? [s:above(a:f, l:s.start[0], l:closes), 0] : l:s.start
  for l:p in l:i.ports
    if index(l:old, l:p.name) >= 0 || has_key(l:p, 'actual') || l:p.direction ==# 'interface'
          \ || index(get(l:i, 'byName', []), l:p.name) >= 0
      continue
    endif
    if s:named(l:body, l:p.name)
      " Never duplicate a binding in an inactive arm or a commented stub.
      call add(a:f.summary, '  ! keep conditional or commented .' . l:p.name)
      call s:guard_port(a:f, a:group, [l:p.name])
      continue
    elseif s:unsettled(s:under(a:f, l:i, l:p.name), 2)
      call add(l:open, l:p.name)
      continue
    endif
    let l:name = ''
    if a:wires && l:p.direction ==# 'output' && !has_key(a:f.wires, l:p.name) && cavim#names#is_plain(l:p.name)
          \ && s:used_undeclared(a:f.before, l:p.name)
      " Its declaration belongs above that use: AutoWire's work.
      let l:name = l:p.name
      let a:f.wires[l:name] = 1
      call add(a:f.summary, '  ! ' . l:name . ' is used here and not declared: :CvAutoWire declares it')
    elseif a:wires && l:p.direction ==# 'output' && l:s.direct && l:p.vector && l:p.bits
          \ && l:p.type =~# '^\%(logic\|reg\|bit\)\%(\s\+signed\)\=\s*\%(\[\d\+:\d\+\]\)\=$'
          \ && empty(filter(copy(a:group.copies), 'v:val.ports[index(l:ports, l:p.name)].type !=# l:p.type'))
      let l:try = s:wire_name(l:i, cavim#names#plain(l:p.name))
      if l:try =~# '^\h\w*$' && !has_key(a:f.wires, l:try) && match(a:f.before, '\C\<' . l:try . '\>') < 0
        let l:name = l:try
        let a:f.wires[l:name] = 1
        let l:range = s:range(a:group.copies, index(l:ports, l:p.name), l:at[0] + 1)
        call add(l:decls, 'wire ' . (l:p.signed ? 'signed ' : '') .
              \ (empty(l:range.text) ? '' : l:range.text . ' ') . l:name . ';')
        call add(a:f.summary, '  + ' . l:decls[-1])
        if l:range.fixed
          call add(a:f.summary, '  ! ' . cavim#group#fixed_reason(l:range.fixed) . ': ' . l:name)
        endif
      else
        call add(a:f.summary, '  ! wire name in use or invalid: ' . l:try . ', left open')
      endif
    endif
    call add(l:names, l:p.name)
    let l:style = empty(l:style) && !empty(l:name) ? cavim#inst#binding_style(split(l:body, "\n"), '') : l:style
    call add(l:new, '.' . cavim#names#text(l:p.name) . '(' . (empty(l:name) ? '' : cavim#inst#binding_net(l:name, l:style)) . ')')
    call add(a:f.summary, '  + ' . l:new[-1] . '  ' . l:p.direction . ' ' . l:p.type)
  endfor
  for [l:under, l:same] in cavim#inst#by_condition(s:header, l:open, empty(l:open) ? [] : s:place(a:f, l:s.start))
    call add(l:notes, s:not_written(l:same, l:under, s:autoinst_writes(a:f, l:i, l:under, l:same)))
  endfor
  let a:f.summary += map(copy(l:notes), '"  ! " . v:val')
  call s:guard_port(a:f, a:group, l:i.stay + l:open + map(copy(l:i.stay_params), '"#" . v:val'))
  if !empty(l:decls)
    call s:add(a:f, l:at, l:at, l:at[1] ? join(l:decls, "\n" . l:indent) . "\n" . l:indent
          \ : join(map(l:decls, 'l:indent . v:val . "\n"'), ''))
  endif
  let l:removed = deepcopy(a:f.edits)
  if !empty(l:new)
    for l:way in ['last', 'first', 'comma']
      let a:f.edits = deepcopy(l:removed)
      if s:add_ports(a:f, l:i, l:new, l:kept, l:way) && s:stands(a:f, l:s.open, l:s.close, l:names)
        return
      endif
    endfor
    let a:f.edits = l:removed
  endif
  if !s:stands(a:f, l:s.open, l:s.close, [])
    throw 'CvUpdate: cannot remove a binding behind a translate_off region at ' . l:i.path
  elseif empty(l:new)
    if empty(a:f.edits) && !empty(l:notes)
      throw printf('CvUpdate: %s (%s)', join(l:notes, '; '), a:group.paths[0])
    endif
    return
  elseif l:body !~# s:guard && !empty(l:s.ports) && s:slice(a:f, l:s.ports[0][0], l:s.ports[0][1]) !~# '^\.'
    throw printf('CvUpdate: %s:%d  %s: no place for a new port next to the macros in its port list, edit it by hand',
          \ fnamemodify(cavim#lsp#fname_from_uri(l:i.uri), ':~:.'), l:i.line, l:s.name)
  endif
  throw printf('CvUpdate: conditional first connection at %s: no place for a new one that is right with and without its %s',
        \ l:i.path, cavim#inst#switches(l:body) ? 'translate_off region' : '`ifdef')
endfunction

" The indent of an instance's bindings and the column of their '(' when
" they are aligned (0: written `.name(`), from the lines that start with one.
function! s:binding_layout(f, site, default) abort
  let l:indent = ''
  let l:width = 0
  for l:n in range(a:site.open[0], a:site.close[0])
    let l:m = matchlist(a:f.before[l:n], '\C^\(\s*\)\(\.\%(\h[[:alnum:]_$]*\|\\\S\+\s\)\)\(\s*\)(')
    if empty(l:m)
      continue
    endif
    if empty(l:indent)
      let l:indent = l:m[1]
    endif
    if !empty(l:m[3])
      let l:width = max([l:width, strlen(l:m[2] . l:m[3])])
    endif
  endfor
  return [empty(l:indent) ? a:default : l:indent, l:width]
endfunction

function! s:pad_binding(text, width) abort
  if !a:width
    return a:text
  endif
  let l:name = matchstr(a:text, '\C^\.\%(\h[[:alnum:]_$]*\|\\\S\+\s\)')
  return l:name . repeat(' ', max([1, a:width - strlen(l:name)])) . strpart(a:text, strlen(l:name))
endfunction

" left: why an instance is not updated, by its path; the others are.
function! s:plan(selected, wires) abort
  let l:plan = {'files': {}, 'edit': {'changes': {}}, 'overlay': [], 'summary': [], 'diff': [], 'extra': [], 'left': {}}
  for l:g in a:selected
    let l:path = cavim#lsp#fname_from_uri(l:g.inst.uri)
    if !has_key(l:plan.files, l:path)
      let l:plan.files[l:path] = s:file(l:g.inst.uri)
    endif
    let l:f = l:plan.files[l:path]
    let l:before = [l:f.edits, copy(l:f.summary), copy(l:f.guarded), copy(l:f.wires)]
    let l:f.edits = []
    try
      call s:update_site(l:f, l:g, a:wires)
      let l:f.edits = l:before[0] + l:f.edits
    catch /^CvUpdate: \%(stale instance location\|invalid source position\)\@!/
      let [l:f.edits, l:f.summary, l:f.guarded, l:f.wires] = l:before
      let l:plan.left[l:g.paths[0]] = matchstr(v:exception, '^CvUpdate: \zs.*')
    endtry
  endfor
  for l:path in sort(keys(l:plan.files))
    let l:f = l:plan.files[l:path]
    let l:after = cavim#lsp#apply_text_edits_to_lines(l:f.before, l:f.edits)
    if l:after ==# l:f.before
      for l:g in filter(copy(a:selected), 'v:val.inst.uri ==# l:f.uri && !has_key(l:plan.left, v:val.paths[0])')
        let l:plan.left[l:g.paths[0]] = 'no safe changes for ' . l:g.paths[0] . ' in ' . fnamemodify(l:path, ':~:.')
      endfor
      call remove(l:plan.files, l:path)
      continue
    endif
    let l:heading = '== ' . fnamemodify(l:path, ':~:.')
          \ . ' [' . cavim#connect#file_state(l:path, keys(l:plan.files)) . ']'
    let l:plan.summary += [l:heading] + l:f.summary
    let l:plan.diff += [l:heading] + split(diff(l:f.before, l:after, {'output': 'unified'}), "\n")
    let l:plan.edit.changes[l:f.uri] = l:f.edits
    let l:plan.overlay += [l:f.uri, join(l:after, "\n") . "\n"]
  endfor
  let l:why = map(sort(keys(l:plan.left)), 'l:plan.left[v:val]')
  if empty(l:plan.files)
    throw 'CvUpdate: ' . join(l:why[: 2], '; ') . (len(l:why) > 3 ? printf(' and %d more', len(l:why) - 3) : '')
  endif
  let l:plan.summary = map(l:why, '"! not updated: " . v:val') + l:plan.summary
  for l:g in s:updated(a:selected, l:plan)
    let l:plan.extra += l:g.paths[1:]
  endfor
  return l:plan
endfunction

" The selected ones that the plan updates.
function! s:updated(selected, plan) abort
  return filter(copy(a:selected), '!has_key(a:plan.left, v:val.paths[0])')
endfunction

" The instances that a plan leaves out, for the last message.
function! s:refused(left) abort
  let l:why = map(sort(keys(a:left)), 'a:left[v:val]')
  return empty(l:why) ? [] : [printf('%d instance(s) not updated: %s%s', len(l:why), l:why[0],
        \ len(l:why) > 1 ? printf(' and %d more', len(l:why) - 1) : '')]
endfunction

" Whether each place has all of its instances below one instance of the parent: a
" generate loop, which nobody else shares.  A component of a path that no block of
" the file has as its label is taken for an instance.
function! s:one_parent(selected, plan) abort
  for l:g in a:selected
    let l:lines = a:plan.files[cavim#lsp#fname_from_uri(l:g.inst.uri)].before
    let l:parents = {}
    let l:labels = {}
    for l:path in l:g.paths
      let l:parts = split(l:path, '\.')[:-2]
      while !empty(l:parts)
        let l:label = matchstr(l:parts[-1], '^[^[]*')
        if !has_key(l:labels, l:label)
          let l:labels[l:label] = l:label =~# '^genblk\d\+$' || match(l:lines, '\C\<begin\s*:\s*' . escape(l:label, '\$.*~') . '\>') >= 0
        endif
        if !l:labels[l:label]
          break
        endif
        call remove(l:parts, -1)
      endwhile
      let l:parents[join(l:parts, '.')] = 1
    endfor
    if len(l:parents) > 1
      return 0
    endif
  endfor
  return 1
endfunction

function! s:preview(sites, selected, module) abort
  let l:selected = a:selected
  let l:wires = 0
  let l:diff = 0
  let l:page = 0
  while !empty(l:selected)
    let l:plan = s:plan(l:selected, l:wires)
    let l:updated = s:updated(l:selected, l:plan)
    let l:body = s:note + (l:diff ? l:plan.diff : l:plan.summary)
    let l:n = max([1, min([13, &lines/2 - 5])])
    let l:pages = max([1, (len(l:body)+l:n-1)/l:n])
    let l:page = l:page % l:pages
    let l:title = printf('CvUpdate %s: %d sites, %d shared paths, %d files  %s  %d/%d', a:module,
          \ len(l:updated), len(l:plan.extra), len(l:plan.files), l:wires ? 'output wires' : 'open ports', l:page+1, l:pages)
    call cavim#ui#preview('CvUpdate', [l:title] + l:body[l:page*l:n : (l:page+1)*l:n-1])
    let l:c = cavim#ui#confirm_choice('CvUpdate?', "&Apply\n&Instances\n&Wires\n&Diff\n&Page", 0)
    if l:c == 1
      if !empty(l:plan.extra) && !s:one_parent(l:updated, l:plan) && !cavim#ui#confirm("Shared source also changes:\n  " .
            \ join(l:plan.extra, "\n  ") . "\nApply to all these paths?", "&Apply\n&Cancel", 2)
        return {}
      endif
      return {'plan': l:plan, 'asked': l:selected, 'selected': l:updated, 'wires': l:wires}
    elseif l:c == 2
      let l:selected = s:pick(a:sites)
    elseif l:c == 3
      let l:wires = !l:wires
    elseif l:c == 4
      let l:diff = !l:diff
    elseif l:c == 5
      let l:page += 1
      continue
    else
      return {}
    endif
    let l:page = 0
  endwhile
  return {}
endfunction

function! s:paths(scan) abort
  return sort(flatten(map(copy(a:scan.groups), 'copy(v:val.paths)')))
endfunction

function! s:verify(args, scan, chosen) abort
  " Conditional-branch checks require the exact didOpen text. Only load
  " hidden targets after both the preview and shared-source confirmation.
  if !cavim#connect#open_route_files(keys(a:chosen.plan.edit.changes))
    throw 'CvUpdate: update targets did not attach, nothing changed'
  endif
  let l:proposed = s:scan(a:args + a:chosen.plan.overlay)
  for l:i in l:proposed.groups
    let l:file = get(a:chosen.plan.files, cavim#lsp#fname_from_uri(l:i.uri), {})
    let l:guarded = get(get(l:file, 'guarded', {}), l:i.path, [])
    if !empty(l:guarded)
      call filter(l:i.ports, 'index(l:guarded, v:val.name) < 0')
      call filter(l:i.bindings, 'index(l:guarded, v:val.name) < 0')
      call filter(l:i.overrides, 'index(l:guarded, "#" . v:val.name) < 0')
    endif
  endfor
  let l:pending = cavim#impact#updates(l:proposed)
  " One with .* that is taken from the text is only counted when it is complete.
  let l:after = s:paths(l:proposed)
  let l:done = filter(flatten(map(filter(copy(a:chosen.selected), 's:by_name(v:val.inst)'), 'copy(v:val.paths)')),
        \ 'index(l:after, v:val) < 0')
  if get(l:proposed, 'complete', 0) - get(a:scan, 'complete', 0) != len(l:done)
        \ || sort(l:after + l:done) !=# s:paths(a:scan)
    throw 'CvUpdate: proposed edit changes the hierarchy'
  endif
  for l:g in a:chosen.selected
    for l:path in l:g.paths
      if has_key(l:pending, l:path)
        throw 'CvUpdate: proposed edit leaves unresolved mappings at ' . l:path
      endif
    endfor
  endfor
  if s:scan(a:args) !=# a:scan || s:plan(a:chosen.asked, a:chosen.wires) !=# a:chosen.plan
    throw 'CvUpdate: source changed since preview, nothing applied'
  endif
endfunction

" The module meant without an argument.  An impact list stays with its window
" while the user goes on to another module, so it counts only in the list itself
" (the caller has left it for the source by now) and on a line that it names.
function! s:module(listed) abort
  if empty(a:listed) || s:from_list
    return empty(a:listed) ? cavim#instpath#module() : a:listed
  endif
  let [l:buf, l:line] = [bufnr('%'), line('.')]
  if !empty(filter(getloclist(0), 'v:val.bufnr == l:buf && v:val.lnum == l:line'))
    return a:listed
  endif
  let l:here = cavim#instpath#cursor_module()
  return empty(l:here) ? a:listed : l:here
endfunction

function! cavim#update#run(arg) abort
  let l:loc = getloclist(0, {'context': 1, 'filewinid': 1})
  let l:ctx = l:loc.context
  let l:impact = type(l:ctx) == v:t_dict && get(l:ctx, 'source', '') ==# 'CvImpact'
  let s:from_list = &buftype ==# 'quickfix'
  if s:from_list && (!l:impact || !win_gotoid(l:loc.filewinid))
    call cavim#ui#warn('CvUpdate: run from source or an CvImpact list')
    return 0
  endif
  let l:module = cavim#names#given(empty(a:arg) ? s:module(l:impact ? l:ctx.module : '') : a:arg)
  if empty(l:module)
    call cavim#ui#warn('CvUpdate: specify a module name')
    return 0
  endif
  let l:args = [cavim#lsp#buffer_uri(), l:module]
  try
    let l:scan = s:scan(l:args)
    " Without the text of the module a port under `ifdef would look like one that is gone.
    if !cavim#inst#wait_read(l:module)
      throw 'CvUpdate: the project is still being indexed; try again in a moment'
    endif
    let s:header = call('cavim#inst#header', [l:module] + (empty(l:scan.groups) ? [[]]
          \ : map([l:scan.groups[0].ports, l:scan.groups[0].params], 'map(copy(v:val), "v:val.name")')))
    if has_key(s:header, 'names') && empty(s:header.names) && !empty(l:scan.groups) && !empty(l:scan.groups[0].ports)
      let s:note += [printf('note: the ports of %s could not be read in its text, check those under `ifdef there', l:module)]
    endif
    let l:sites = s:candidates(l:scan)
    if empty(l:sites)
      let l:why = s:nothing(l:module, l:scan)
      call call(len(l:why) == 1 ? 'cavim#ui#result' : 'cavim#ui#echo', ['CvUpdate: ' . join(l:why, "\n  "), 'None'])
      return 0
    endif
    let l:selected = s:pick(l:sites)
    if empty(l:selected)
      return 0
    endif
    let l:win = win_getid()
    try
      let l:chosen = s:preview(l:sites, l:selected, l:module)
    finally
      call cavim#ui#close_preview()
      call win_gotoid(l:win)
    endtry
    if empty(l:chosen) || cavim#lsp#buffer_uri() !=# l:args[0]
      return 0
    endif
    call s:verify(l:args, l:scan, l:chosen)
    if cavim#connect#apply_plan('CvUpdate ' . l:module, l:chosen.plan.files, l:chosen.plan.edit)
      call cavim#impact#run(l:module, 0, printf('CvUpdate %s: %d instance(s) updated. ', l:module,
            \ len(l:chosen.selected) + len(l:chosen.plan.extra)) . cavim#lsp#unsaved_note('', '. '),
            \ join(map(s:refused(l:chosen.plan.left) + filter(copy(s:hand), 'v:val =~# "connected by position"'), '". " . v:val'), '')
            \ . s:left_short(l:scan))
      return 1
    endif
  catch /^CvUpdate:/
    call cavim#ui#warn(v:exception)
  finally
    let s:known = []
  endtry
  return 0
endfunction

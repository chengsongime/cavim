" Same-parent, exported and cross-hierarchy groups. The server owns syntax and elaboration.
" Keep the plan inert until the whole selected set passes a second check.
let s:id = '^[A-Za-z_][A-Za-z_0-9$]*$'
let s:conditional = ' has every connection inside `ifdef, connect one outside it first'
let s:twice = ' stands in another `ifdef branch too, connect each by hand'
let s:region = ' between translate_off and translate_on, '

" The files of the filelist that are not there: the first one and how many.
function! s:missing(data, of) abort
  let l:m = a:data.missing
  return printf('%d of %d files%s not on disk: %s%s (:cvproject lists them)', l:m.count, l:m.listed, a:of,
        \ fnamemodify(l:m.file, ':t'), l:m.count > 1 ? ', ...' : '')
endfunction

" Why the server did not see all of what an edit needs.
function! s:incomplete(data) abort
  if has_key(a:data, 'stopped') || get(a:data, 'limit', 0)
    let l:why = cavim#impact#why(a:data)
  elseif has_key(a:data, 'why')
    let l:why = empty(a:data.why.uri) ? a:data.why.message : cavim#impact#where(a:data.why)
  elseif type(get(a:data, 'firstError', 0)) == v:t_dict
    let l:why = 'first error ' . cavim#impact#where(a:data.firstError)
  else
    let l:why = 'no error to name, :CvLint checks the design'
  endif
  return 'incomplete design: ' . l:why . (has_key(a:data, 'missing') ? '; ' . s:missing(a:data, '') : '')
endfunction

" args[4]: which elaborated parent to describe.  Read-only callers name one
" ("*" is the first).  "=" is for wiring inside the module, which reaches all
" of its instances: the answer lists the ones that elaborate differently.
" Without it the parent has to be the only one, since new ports of a shared
" module would be left open at its other users.
function! s:query(args) abort
  for l:b in getbufinfo({'bufmodified': 1, 'bufloaded': 1})
    if cavim#lsp#is_attached(l:b.bufnr)
      call listener_flush(l:b.bufnr)
    endif
  endfor
  let l:r = cavim#lsp#execute('lazyverilog.groupEndpoints', a:args)
  if type(get(l:r, 'result', 0)) != v:t_dict
    throw 'Group: ' . get(l:r, 'error', 'requires C4 server')
  endif
  let l:data = get(l:r.result, 'current', l:r.result)
  if has_key(l:data, 'error')
    if l:data.error ==# 'no compilation group for this file'
      throw 'Group: no compilation group for this file, check ' . cavim#eda#toml_name() . ' and filelist'
    endif
    throw 'Group: ' . l:data.error
  endif
  let l:inspect = index(['', '='], get(a:args, 4, '')) < 0
  let l:blocking = get(l:data, 'blocking', v:null)
  if type(l:blocking) == v:t_dict && !l:inspect
    throw 'Group: incomplete design, fix this error first: ' . cavim#impact#where(l:blocking)
          \ . (has_key(l:data, 'missing') ? '; ' . s:missing(l:data, '') : '')
  endif
  if (get(l:data, 'partial', 1) && !l:inspect) || !has_key(l:data, 'header')
    throw 'Group: ' . s:incomplete(l:data)
  endif
  let l:data.notes = []
  let l:data.inspect = l:inspect
  if has_key(l:data, 'missing')
    call add(l:data.notes, s:missing(l:data, ' of the filelist are'))
  endif
  if type(l:blocking) == v:t_dict
    call add(l:data.notes, 'error in this module: ' . cavim#impact#where(l:blocking))
  endif
  if get(l:data, 'errors', 0)
    call add(l:data.notes, printf('%d error(s) elsewhere in the design, not checked here; first: %s',
          \ l:data.errors, cavim#impact#where(l:data.firstError)))
  endif
  if get(l:data, 'parents', 1) > 1
    let l:paths = get(l:data, 'parentPaths', [])
    call add(l:data.notes, l:inspect ? printf('%s has %d instances, widths shown for one', a:args[1], l:data.parents)
          \ : printf('%s has %d instances, all of them get this wiring: %s%s', a:args[1], l:data.parents,
          \ join(l:paths[:2], ', '), l:data.parents > 3 ? ', ...' : ''))
  endif
  if !l:inspect
    for [l:name, l:block] in items(get(l:data, 'generated', {}))
      throw printf('Group: %s is in generate block %s, only direct children of %s can be connected',
            \ l:name, l:block, a:args[1])
    endfor
  endif
  if len(l:data.instances) != (empty(a:args[3]) ? 1 : 2)
    let l:known = cavim#group#child_names(a:args[0], a:args[1])
    let l:wrong = filter([a:args[2], a:args[3]], '!empty(v:val) && index(l:known, v:val) < 0')
    if !empty(l:known) && !empty(l:wrong)
      throw printf('Group: %s is not one of the direct children of %s: %s%s', l:wrong[0], a:args[1], join(l:known[:7], ', '),
            \ len(l:known) > 8 ? printf(' and %d more', len(l:known) - 8) : '')
    endif
    if has_key(l:data, 'missing')
      let l:there = map(copy(l:data.instances), 'split(v:val.path, "\\.")[-1]')
      throw printf('Group: the module of %s is not there, %s',
            \ join(filter([a:args[2], a:args[3]], '!empty(v:val) && index(l:there, v:val) < 0'), ', '), s:missing(l:data, ''))
    endif
    throw 'Group: ' . (empty(a:args[3]) ? a:args[2] . ' must be a direct child of ' : 'both instances must be direct children of ') . a:args[1]
          \ . ' (not elaborated there: wrong name, inactive generate branch or unknown module)'
  endif
  return l:data
endfunction

" A field is the port name without the group prefix.  Many projects also mark
" the direction in the name, on every port of the group: cfg_awvalid_i and
" cfg_awready_o, or i_wb_cyc and o_wb_ack.  That mark differs at the two ends
" of one wire, so it is not part of the field; it is kept in the entry to name
" new ports the same way.  One port without a matching mark and all names are
" taken literally (the I of I/Q data is not a direction).
let s:marks = {'input': ['i', 'in'], 'output': ['o', 'out'], 'inout': ['io', 'inout', 'b']}

function! s:marked(port, prefix, style) abort
  for l:m in s:marks[get({'input': 'input', 'output': 'output'}, a:port.direction, 'inout')]
    if a:style ==# 'suffix'
      let l:rest = strpart(a:port.name, strlen(a:prefix) + 1)
      if stridx(a:port.name, a:prefix . '_') == 0 && l:rest =~? '^.\+_' . l:m . '$'
        return {'key': l:rest[: -strlen(l:m) - 2], 'before': '', 'after': '_' . l:rest[-strlen(l:m) :]}
      endif
    elseif a:port.name =~# '^\c' . l:m . '_\C' . a:prefix . '_.'
      let l:n = strlen(l:m) + 1
      return {'key': strpart(a:port.name, l:n + strlen(a:prefix) + 1),
            \ 'before': strpart(a:port.name, 0, l:n), 'after': ''}
    endif
  endfor
  return {}
endfunction

function! cavim#group#split_ports(ports, prefix) abort
  let l:plain = filter(copy(a:ports), 'stridx(v:val.name, a:prefix . "_") == 0')
  let l:style = 'suffix'
  if empty(l:plain)
    let l:style = 'prefix'
    let l:plain = filter(copy(a:ports), 'v:val.name =~# "^\\c\\%(i\\|in\\|o\\|out\\|io\\|inout\\|b\\)_\\C" . a:prefix . "_."')
  endif
  let l:parts = map(copy(l:plain), 's:marked(v:val, a:prefix, l:style)')
  if index(l:parts, {}) >= 0
    let l:parts = l:style ==# 'prefix' ? [] : map(copy(l:plain),
          \ '{"key": strpart(v:val.name, strlen(a:prefix) + 1), "before": "", "after": ""}')
  endif
  return map(l:parts, 'extend(v:val, {"port": l:plain[v:key]})')
endfunction

function! s:fields(inst, prefix, data) abort
  let l:map = {}
  for l:b in a:inst.bindings
    if l:b.kind ==# 'wildcard' && get(a:data, 'inspect', 0)
      continue
    endif
    if empty(l:b.name) || has_key(l:map, l:b.name)
      throw 'Group: positional, wildcard or duplicate binding in ' . a:inst.path
    endif
    let l:map[l:b.name] = l:b
  endfor
  let l:fields = {}
  let l:entries = cavim#group#split_ports(a:inst.ports, a:prefix)
  if get(a:data, 'inspect', 0)
    " The name of one port, which wins over a group only for an interface.
    let l:whole = filter(copy(a:inst.ports), 'v:val.name ==# a:prefix && (empty(l:entries) || v:val.direction ==# "interface")')
    if !empty(l:whole)
      let l:entries = [{'key': a:prefix, 'before': '', 'after': '', 'whole': 1, 'port': l:whole[0]}]
    endif
  elseif get(a:data, 'export', 0) && empty(l:entries)
    let l:entries = map(filter(copy(a:inst.ports), 'v:val.name ==# a:prefix'),
          \ '{"key": a:prefix, "before": "", "after": "", "whole": 1, "port": v:val}')
  endif
  for l:e in l:entries
    if l:e.port.name !~# s:id
      throw printf('Group: port %s of %s has an escaped name, which is not written here: connect this group by hand',
            \ trim(cavim#names#text(l:e.port.name)), a:inst.path)
    elseif empty(l:e.key) || has_key(l:fields, l:e.key)
      throw 'Group: invalid or duplicate field ' . l:e.port.name
    endif
    let l:fields[remove(l:e, 'key')] = extend(l:e, {'binding': get(l:map, l:e.port.name, {}),
          \ 'ranges': get(get(get(a:data, 'ranges', {}), a:inst.path, {}), l:e.port.name, [])})
  endfor
  return l:fields
endfunction

" The field of a port given by its full name, `bus_out_if`: that of the other
" end which its name ends with (`if`), or the only one there. With two full
" names it is the end they share, else the first name.
function! s:pair_whole(maps) abort
  let l:whole = map(copy(a:maps), 'len(v:val) == 1 && has_key(values(v:val)[0], "whole") ? keys(v:val)[0] : ""')
  if len(a:maps) != 2 || l:whole ==# ['', '']
    return a:maps
  endif
  let l:maps = copy(a:maps)
  if index(l:whole, '') < 0
    let l:n = 0
    let l:words = map(copy(l:whole), 'reverse(split(v:val, "_"))')
    while l:n < min(map(copy(l:words), 'len(v:val)')) && l:words[0][l:n] ==# l:words[1][l:n]
      let l:n += 1
    endwhile
    let l:key = l:n ? join(reverse(l:words[0][: l:n - 1]), '_') : l:whole[0]
    return map(l:maps, '{l:key: values(v:val)[0]}')
  endif
  let l:i = empty(l:whole[0])
  let l:others = keys(a:maps[!l:i])
  let l:ends = filter(copy(l:others), 'l:whole[l:i] =~# "\\V_" . v:val . "\\$"')
  let l:key = len(l:others) == 1 ? l:others[0] : get(sort(l:ends, {a, b -> len(b) - len(a)}), 0, l:whole[l:i])
  let l:maps[l:i] = {l:key: values(l:maps[l:i])[0]}
  return l:maps
endfunction

" M_AXI_AWVALID and s_axi_awvalid: when the two ends spell every field in a
" different case, pair them in lower case.
function! s:same_case(maps) abort
  if len(a:maps) != 2 || !empty(filter(keys(a:maps[0]), 'has_key(a:maps[1], v:val)'))
    return a:maps
  endif
  let l:out = []
  for l:m in a:maps
    let l:low = {}
    for [l:k, l:v] in items(l:m)
      if has_key(l:low, tolower(l:k))
        return a:maps
      endif
      let l:low[tolower(l:k)] = l:v
    endfor
    call add(l:out, l:low)
  endfor
  return empty(filter(keys(l:out[0]), 'has_key(l:out[1], v:val)')) ? a:maps : l:out
endfunction

" How to write the width of a new wire or port, `level` modules above the
" endpoint's parent.  The server spells it with that module's parameters when
" it can prove the value, so the wire follows a later parameter change; the
" elaborated number is the fallback.  A port list sees header parameters only.
" A wire may use a localparam declared before line `before`, and then has to
" be declared after it.  `fixed`: the number can go stale, see fixed_reason().
function! cavim#group#range(ends, levels, port, before) abort
  let l:result = {'text': a:ends[0].port.range, 'after': {}, 'fixed': 0}
  for l:i in sort(range(len(a:ends)), {a, b -> (a:ends[b].port.direction ==# 'output') - (a:ends[a].port.direction ==# 'output')})
    let l:list = get(a:ends[l:i], 'ranges', [])
    " What one module cannot spell, those above it cannot either.
    let l:r = get(l:list, a:levels[l:i], {'text': '', 'fixed': get(get(l:list, -1, {}), 'fixed', 0)})
    if empty(l:r.text)
      let l:result.fixed = max([l:result.fixed, get(l:r, 'fixed', 0) * 2])
      continue
    endif
    if l:r.header
      return {'text': l:r.text, 'after': {}, 'fixed': get(l:r, 'fixed', 0) * 2}
    endif
    " An end outside the `ifdef branch that has the localparam needs it later.
    let l:after = map(copy(a:ends), 'get(get(v:val, "ranges", []), a:levels[v:key], {})')
    call map(filter(l:after, 'get(v:val, "text", "") ==# l:r.text'), 'v:val.after')
    if !a:port && empty(filter(copy(l:after), 'type(v:val) != v:t_dict || v:val.line >= a:before'))
      return {'text': l:r.text, 'after': s:declare_at(l:after[0], l:after), 'fixed': get(l:r, 'fixed', 0) * 2}
    endif
    let l:result.fixed = 1
  endfor
  return l:result
endfunction

" The same for a wire or port of a group, which can have several packed
" dimensions: those are numbers.
function! s:range(ends, levels, port, before) abort
  let l:dims = s:packed(a:ends[0].port)
  return empty(l:dims) ? cavim#group#range(a:ends, a:levels, a:port, a:before) : {'text': l:dims, 'after': {}, 'fixed': 3}
endfunction

function! cavim#group#fixed_reason(fixed) abort
  return a:fixed == 3 ? 'fixed width (several packed dimensions)'
        \ : a:fixed == 1 ? 'fixed width (its parameters are not visible at the declaration)'
        \ : 'fixed width (a macro, package or function sets it)'
endfunction

" Declarations go after the module header, or after the last localparam that
" one of them names (after its `include or `endif).
function! s:declare_at(header, after) abort
  let l:at = a:header
  for l:a in a:after
    if !empty(l:a) && (l:a.line > l:at.line || (l:a.line == l:at.line && l:a.col > l:at.col))
      let l:at = l:a
    endif
  endfor
  return l:at
endfunction

" insts: the declaration stands above them.
function! s:declare(before, header, after, insts, lines) abort
  let l:start = s:body_start(a:before, a:header, min(map(copy(a:insts), 'v:val.open.line')))
  let l:at = s:declare_at(l:start, a:after)
  " One blank line behind them, not a second one below the imports.
  let l:gap = l:at is l:start && l:at isnot a:header && get(a:before, l:at.line, 'x') !~# '\S' ? '' : "\n"
  return [l:at, get(l:at, 'token', ';'), "\n" . join(a:lines, "\n") . l:gap]
endfunction

" Comments, strings and conditional directives, and the rest of a list.  (\S is
" a line break too.)
let s:words = '\C\\[^[:space:]]\+\|"\%(\\.\|[^"\\]\)*"\|//[^\n]*\|/\*\_.\{-}\*/\|`\%(ifn\=def\|elsif\)\s\+\w\+\|`\w\+'
let s:list_words = s:words . '\|[][(){},]\|[^[:space:]][^[:space:]"\\/`()[\]{},]*'

" A line without one of these has none of s:words that count.  (Vim finds plain text
" some ten times as fast as a pattern with branches.)
let s:plain = ['`', '/\*', '\ctranslate_', '\csynthesis']
" A block comment that goes on in the next line.
let s:open_comment = '^\%(//[^\n]*\|/\*\_.\{-}\*/\|"\%(\\.\|[^"\\]\)*"\|\%(//\|/\*\)\@!\_.\)*/\*\%(\_.*\*/\)\@!'

" Reads before from at up to line last for s:next(), a line at a time: in one long
" text each word takes longer.  a:1: only lines that match one of these.
function! s:reader(before, at, last, words, ...) abort
  " (No search goes on behind last.)
  let l:reader = {'before': a:last < len(a:before) ? a:before[: a:last - 1] : a:before, 'next': a:at.line - 1, 'last': a:last, 'words': a:words, 'only': [], 'found': []}
  call s:read(l:reader)
  let l:reader.only = a:0 ? a:1 : []
  let l:reader.found = map(copy(l:reader.only), 'match(l:reader.before, v:val, l:reader.next)')
  let l:reader.pos = a:at.col
  return l:reader
endfunction

function! s:read(reader) abort
  let l:at = a:reader.next
  if !empty(a:reader.only)
    call map(a:reader.found, 'v:val < 0 || v:val >= l:at ? v:val : match(a:reader.before, a:reader.only[v:key], l:at)')
    let l:at = min(filter(copy(a:reader.found), 'v:val >= 0') + [a:reader.last])
  endif
  if l:at >= a:reader.last
    return 0
  endif
  let l:text = a:reader.before[l:at]
  let l:end = l:at
  while stridx(l:text, '/*') >= 0 && l:text =~# s:open_comment
    let l:more = match(a:reader.before, '\*/', l:end + 1)
    if l:more < 0
      break
    endif
    let l:text .= "\n" . join(a:reader.before[l:end + 1 : l:more], "\n")
    let l:end = l:more
  endwhile
  call extend(a:reader, {'text': l:text, 'line': l:at + 1, 'pos': 0, 'next': l:end + 1})
  return 1
endfunction

" The next word, '' at the end.
function! s:next(reader) abort
  while 1
    let [l:word, l:from, l:to] = matchstrpos(a:reader.text, a:reader.words, a:reader.pos)
    if l:from >= 0
      let a:reader.pos = l:to
      return l:word
    elseif !s:read(a:reader)
      return ''
    endif
  endwhile
endfunction

" What the lists and bodies that begin in one branch of an `ifdef have in every
" configuration: end is the place of the last `endif that closes an `ifdef from
" above at ({}: none), closes how many there are.  Behind it, or else behind
" at, up to line last or the end of a list: how many items (items), how many of them outside of `ifdef and
" translate_off (always), whether it goes on with a comma, and whether synthesis
" leaves it out (off).  regions: whether the text has a translate_off.
function! s:common(before, at, last, words) abort
  return s:once(function('s:read_common'), [a:before, a:at, a:last, a:words])
endfunction

" What Read says for args, the first one the text: read once per text, since a module
" is looked at for each of its variants.  Not to be changed by the caller.
function! s:once(Read, args) abort
  let l:n = indexof(s:read_once, {_, once -> once.before is a:args[0]})
  if l:n < 0
    " (A route goes through the texts of several files.  The same text again, as that of the
    " last check or command, has the same of all that is not from another file.)
    let l:same = indexof(s:read_once, {_, once -> once.before ==# a:args[0]})
    let l:found = l:same < 0 ? {} : filter(copy(s:read_once[l:same].found), 'v:key !~# "_\\%(modules\\|of_module\\|read_shaky\\)''"')
    let s:read_once = s:read_once[max([0, len(s:read_once) - 7]) :] + [{'before': a:args[0], 'found': l:found}]
  endif
  let l:found = s:read_once[l:n].found
  let l:key = string([a:Read] + map(a:args[1:], {_, v -> type(v) == v:t_dict ? [v.line, v.col] : v}))
  if !has_key(l:found, l:key)
    let l:found[l:key] = call(a:Read, a:args)
  endif
  return l:found[l:key]
endfunction
let s:read_once = []

let s:to_semicolon = '^[^`"/*]*;'

function! s:read_common(before, at, last, words) abort
  let l:out = {'end': {}, 'closes': 0, 'items': 0, 'always': 0, 'comma': 0, 'off': 0, 'regions': 0}
  let l:body = a:words ==# s:words
  " (What stands before the `(` on its line, an import too, is not of the list.)
  let l:first = l:body ? '' : strpart(a:before[a:at.line - 1], a:at.col)
  let l:end = l:body ? match(a:before, '`endif', a:at.line - 1) : l:first =~# s:to_semicolon ? a:at.line - 1 : match(a:before, s:to_semicolon, a:at.line)
  if l:body ? l:end < 0 || l:end >= a:last : l:end >= 0 && match([l:first] + a:before[a:at.line : l:end], join(s:plain, '\|')) < 0
    " No `endif, or nothing of this in the list.
    return l:out
  endif
  " (Only a comment with translate_off counts.)
  let l:reader = s:reader(empty(s:once(function('s:switches'), [a:before])) ? s:bare(a:before) : a:before, a:at, a:last, a:words, l:body ? s:plain : [])
  " other: inside the other branches, where the list opens once more.
  let [l:open, l:level, l:off, l:start, l:other] = [0, 0, 0, 1, 0]
  while l:level >= 0
    let l:word = s:next(l:reader)
    if empty(l:word)
      break
    elseif l:other && l:word !~# '^`\%(ifn\=def\|endif\)\>'
      continue
    elseif l:word =~# '^/[/*]'
      if cavim#inst#switches(l:word)
        let l:off = cavim#inst#left_out(l:word)
        let l:out.regions = 1
      endif
    elseif l:word =~# '^`ifn\=def\>'
      let l:open += 1
    elseif l:word ==# '`endif' && l:open
      let l:open -= 1
    elseif l:word ==# '`endif'
      call extend(l:out, {'end': s:place(a:before, a:at.uri, l:reader), 'closes': l:out.closes + 1, 'items': 0, 'always': 0, 'comma': 0, 'off': l:off})
      let [l:start, l:other] = [1, 0]
    elseif l:word =~# '^`\%(else\|elsif\)\>'
      let l:other = !l:open
    elseif l:word ==# '`include'
      continue
    elseif l:word =~# '^[([{]$'
      let l:level += 1
    elseif l:word =~# '^[])}]$'
      let l:level -= 1
    elseif l:level
      continue
    elseif l:word ==# ','
      let l:out.comma = l:out.comma || l:start && !l:out.always
      let l:start = 1
    elseif l:start
      let l:out.items += 1
      let l:out.always += !l:open && !l:off
      let l:start = 0
    endif
  endwhile
  return l:out
endfunction

" The place of the last character that reader has read, for text_edits().
function! s:place(before, uri, reader) abort
  let l:lines = split(strpart(a:reader.text, 0, a:reader.pos), "\n", 1)
  let l:at = {'uri': a:uri, 'line': a:reader.line + len(l:lines) - 1, 'col': strlen(l:lines[-1])}
  let l:at.token = a:before[l:at.line-1][l:at.col-1]
  return l:at
endfunction

" Where the first items of the list that opens at open go: behind its `(`, or behind
" the `endif when that stands in a branch.
function! s:list_start(before, open) abort
  let l:list = s:common(a:before, a:open, len(a:before), s:list_words)
  return empty(l:list.end) ? extend({'token': '('}, a:open) : copy(l:list.end)
endfunction

" Why no new item can go there: no comma behind it is right in every configuration
" and for synthesis.  '' when one can.
function! s:no_place(before, open, item) abort
  let l:list = s:common(a:before, a:open, len(a:before), s:list_words)
  if l:list.closes && l:list.comma
    return ' goes on with a comma behind `endif, write the new ' . a:item . ' by hand'
  elseif l:list.off && l:list.always
    return ' has its `endif' . s:region . 'write the new ' . a:item . ' by hand'
  elseif l:list.closes ? !l:list.always || l:list.off : l:list.regions && l:list.items && !l:list.always
    return ' has no ' . a:item . ' outside `ifdef or translate_off, ' . (a:item ==# 'port' ? 'declare' : 'connect') . ' one there first'
  endif
  return ''
endfunction

" The branches that are open after this directive: per `ifdef its number, that of the
" branch (at), the conditions of the branch (if) and those of what comes behind it (else).
function! s:branch(open, word) abort
  let l:word = substitute(a:word, '\s\+', ' ', '')
  if l:word =~# '^`if'
    let s:ifdefs = get(s:, 'ifdefs', 0) + 1
    call add(a:open, {'id': s:ifdefs, 'at': 0, 'if': [l:word], 'else': [l:word =~# '^`ifdef' ? '`ifndef' . l:word[6:] : '`ifdef' . l:word[7:]]})
  elseif !empty(a:open) && l:word ==# '`endif'
    call remove(a:open, -1)
  elseif !empty(a:open) && l:word =~# '^`els'
    let l:last = a:open[-1]
    let a:open[-1] = {'id': l:last.id, 'at': l:last.at + 1, 'if': l:last.else + (l:word ==# '`else' ? [] : ['`ifdef' . l:word[6:]]),
          \ 'else': l:last.else + (l:word ==# '`else' ? [] : ['`ifndef' . l:word[6:]])}
  endif
endfunction

" The conditions around the whole module whose header ends at header.
function! s:around_module(before, header) abort
  return flattennew(map(s:branches_at(a:before, a:header), 'v:val.if'))
endfunction

" The branches that are open in the line of at, see s:branch().
function! s:branches_at(before, at) abort
  return copy(s:open_at(a:before, {'line': a:at.line, 'col': v:maxcol}))
endfunction

" Those at the place at, each with the place where it begins (from) and that of its
" `ifdef (above).  Not to be changed.
function! s:open_at(before, at) abort
  let l:all = s:once(function('s:scopes'), [a:before])[0].branches
  let l:n = indexof(l:all, {_, v -> v.line > a:at.line || v.line == a:at.line && v.col > a:at.col})
  return l:all[l:n < 0 ? -1 : l:n - 1].open
endfunction

" The places in the module where an instance name opens its list (open), in all
" branches, and the branches around each (in); its module and parameters in each
" configuration (ways), see s:head(); whether a directive stands between the name and
" the list (split).  When the name is there only once (lone): [] if its head has no
" directive and no macro.
function! s:heads(before, header, last, name) abort
  let [l:there, l:lines] = ['\C\<' . a:name . '\>\s*\%($\|[[(/`]\)', s:bare(a:before)]
  let l:first = match(l:lines, l:there, a:header.line - 1)
  let l:next = l:first < 0 ? -1 : match(l:lines, l:there, l:first + 1)
  let l:lone = l:next < 0 || l:next >= a:last
  if l:lone && l:first < 0
    return []
  elseif l:lone
    " From the last `;` in front of the name to its `(`.
    let l:col = match(a:before[l:first], l:there)
    let l:from = s:behind_item(slice(a:before, 0, l:first) + [strpart(a:before[l:first], 0, l:col)], a:header)
    let l:last = l:first + match([strpart(a:before[l:first], l:col)] + a:before[l:first + 1 :], '^[^/]*(')
    if match(a:before[l:from.line - 1 : l:last], '`') < 0
      return []
    endif
  endif
  let l:reader = s:reader(l:lines, a:header, a:last, s:words . '\|[.[:alnum:]_$`\\]\@<!' . a:name . '\>', ['\C' . a:name])
  let [l:out, l:above] = [[], s:open_at(a:before, a:header)]
  while 1
    let l:word = s:next(l:reader)
    if empty(l:word)
      return l:out
    elseif l:word ==# a:name
      let l:at = s:place(a:before, a:header.uri, l:reader)
      let [l:open, l:n] = [s:open_at(a:before, l:at), 0]
      while l:n < min([len(l:above), len(l:open)]) && l:above[l:n].id == l:open[l:n].id && l:above[l:n].at == l:open[l:n].at
        let l:n += 1
      endwhile
      if l:n < len(l:above) && get(l:open, l:n, {'id': 0}).id == l:above[l:n].id
        " Below another header of the module.
        continue
      endif
      let l:open = l:open[l:n :]
      let l:list = s:reader(l:lines, l:at, a:last, s:list_words)
      let l:split = 0
      let l:word = s:next(l:list)
      while l:word =~# '^\%(/[/*]\|\[\|`\%(ifn\=def\|els\|endif\)\)'
        while l:word[0] ==# '[' && s:next(l:list) !~# '^\]\=$'
        endwhile
        let l:split = l:split || l:word[0] ==# '`'
        let l:word = s:next(l:list)
      endwhile
      if l:word ==# '('
        let l:at.col -= strlen(a:name)
        call add(l:out, {'open': s:place(a:before, a:header.uri, l:list), 'in': l:open, 'split': l:split, 'lone': l:lone,
              \ 'ways': map(s:words_before(a:before, a:header, l:at, l:open), 's:head(v:val.words)')})
      endif
    endif
  endwhile
endfunction

" line without its strings and comments, as far as it shows them.
function! s:code(line) abort
  return substitute(substitute(a:line, '"\%(\\.\|[^"\\]\)*"\|/\*.\{-}\*/', '\=repeat(" ", strlen(submatch(0)))', 'g'), '//.*', '', '')
endfunction

" The place behind the last `;` in text that is not above start, else start.
function! s:behind_item(text, start) abort
  let l:n = len(a:text)
  while l:n >= a:start.line
    let l:col = strridx(s:code(a:text[l:n-1]), ';') + 1
    if l:col && (l:n > a:start.line || l:col > a:start.col)
      " (Not one in a comment of several lines, which the last `/*` or `*/` above it tells.)
      let l:lines = slice(a:text, a:start.line - 1, l:n - 1) + [strpart(a:text[l:n-1], 0, l:col)]
      let l:marks = matchstrlist(l:lines, '/\*\|\*/')
      if empty(l:marks) || l:lines[l:marks[-1].idx] !~# s:open_comment
        return {'line': l:n, 'col': l:col}
      endif
    endif
    let l:n -= 1
  endwhile
  return a:start
endfunction

" The words between the last `;` and at, which the branches in are around, in each
" configuration (words) and its conditions (if).  Not each choice of the branches with
" each of another `ifdef: with one of them all are there.
function! s:words_before(before, header, at, in) abort
  let l:start = empty(a:in) ? a:header : a:in[-1].from
  let l:text = slice(a:before, 0, a:at.line - 1) + [strpart(a:before[a:at.line-1], 0, a:at.col)]
  let l:from = s:behind_item(l:text, l:start)
  let l:ways = l:from is l:start && !empty(a:in) ? s:under(s:words_before(a:before, a:header, a:in[-1].above, a:in[:-2]), a:in[-1].if)
        \ : [{'if': flattennew(map(copy(a:in), 'v:val.if')), 'words': []}]
  let l:reader = s:reader(l:text, l:from, len(l:text), s:list_words)
  " above: what stands above each open `ifdef; out: that with the text of its branches.
  let [l:open, l:above, l:out] = [[], [], []]
  while 1
    let l:word = s:next(l:reader)
    if empty(l:word)
      return l:ways
    elseif l:word =~# '^/[/*]'
      continue
    elseif l:word =~# '^`ifn\=def\>'
      call add(l:above, l:ways)
      call add(l:out, [])
      call s:branch(l:open, l:word)
      let l:ways = s:under(l:above[-1], l:open[-1].if)
    elseif l:word !~# '^`\%(els\|endif\)'
      call map(l:ways, {_, way -> extend(way, {'words': way.words + (l:word =~# '.#$' ? [l:word[:-2], '#'] : [l:word])})})
    elseif empty(l:open)
      " Of an `ifdef that the last `;` stands in: another branch has not these words.
      call map(l:ways, {_, way -> extend(way, {'words': empty(way.words) ? [] : ['`']})})
    else
      call add(l:out[-1], l:ways)
      let l:else = l:open[-1].else
      if l:word ==# '`endif'
        call add(l:out[-1], l:open[-1].if ==# l:else ? [] : s:under(l:above[-1], l:else))
        let l:ways = s:either(remove(l:above, -1), remove(l:out, -1))
      else
        let l:ways = l:word ==# '`else' ? s:under(l:above[-1], l:else) : s:under(l:above[-1], l:else + ['`ifdef' . l:word[6:]])
      endif
      call s:branch(l:open, l:word)
    endif
  endwhile
endfunction

" Those of ways that can be there under these conditions.  of: their place in ways.
function! s:under(ways, conditions) abort
  return filter(map(copy(a:ways), {n, way -> {'if': way.if + a:conditions, 'words': way.words, 'of': n}}),
        \ '!s:never_both([a:ways[v:val.of]], [{"if": a:conditions}])')
endfunction

" The ways behind an `ifdef: branches has those of each branch, above those in front of it.
function! s:either(above, branches) abort
  let l:words = map(copy(a:branches), 'map(copy(v:val), "v:val.words")')
  let l:same = len(a:above) == len(a:branches[0]) && empty(filter(copy(l:words), 'v:val !=# l:words[0]'))
  let [l:out, l:seen] = [[], {}]
  for l:branch in l:same ? a:branches[:0] : a:branches
    for l:way in l:branch
      " (All that one way of above has in this branch, of the others one is enough.)
      if l:way.of == l:branch[0].of || !has_key(l:seen, l:way.of)
        let l:seen[l:way.of] = 1
        call add(l:out, {'if': l:same ? a:above[l:way.of].if : l:way.if, 'words': l:way.words, 'of': get(a:above[l:way.of], 'of', 0)})
      endif
    endfor
  endfor
  return l:out
endfunction

" The module (type) and the parameters (params), see s:params(), from the words in front of
" the name of an instance.  type is ` when the words do not tell it.
function! s:head(words) abort
  let l:n = len(a:words) - 1
  while l:n > 0 && a:words[l:n] ==# ','
    " Behind another instance of the statement.
    let l:n = s:bracket(a:words, l:n - 1) - 1
    let l:n = (l:n > 0 && a:words[l:n] ==# ']' ? s:bracket(a:words, l:n) - 1 : l:n) - 1
  endwhile
  let l:from = l:n > 0 && a:words[l:n] ==# ')' ? s:bracket(a:words, l:n) : -1
  if l:n < 0 || l:from >= 0 && l:from < 2
    return {'type': '`', 'params': {}}
  elseif l:from > 0 && a:words[l:from - 1] ==# '#'
    return {'type': a:words[l:from - 2], 'params': s:params(a:words[l:from + 1 : l:n - 1])}
  endif
  return {'type': a:words[l:n], 'params': {}}
endfunction

" The text for each parameter from the words of `#( )`; '*': that of those without a name.
function! s:params(words) abort
  let [l:out, l:n] = [{}, 0]
  while l:n < len(a:words)
    if a:words[l:n] =~# '^\.\h' && get(a:words, l:n + 1, '') ==# '('
      let [l:from, l:level] = [l:n, 0]
      while l:n + 1 < len(a:words) && (l:n == l:from || l:level > 0)
        let l:n += 1
        let l:level += (a:words[l:n] =~# '^[([{]$') - (a:words[l:n] =~# '^[])}]$')
      endwhile
      let l:out[a:words[l:from][1:]] = s:joined(a:words[l:from + 2 : l:n - 1])
    elseif a:words[l:n] !=# ',' || has_key(l:out, '*')
      let l:out['*'] = get(l:out, '*', '') . ' ' . a:words[l:n]
    endif
    let l:n += 1
  endwhile
  return l:out
endfunction

" words as text, which is the same for any blanks between them.  (A ` alone stands for a
" directive, see s:item().)
function! s:joined(words) abort
  return substitute(join(a:words), '[`[:alnum:]_]\@1<! \| \w\@!', '', 'g')
endfunction

" The place in words of the bracket that the one at n closes.
function! s:bracket(words, n) abort
  let [l:n, l:level] = [a:n, 0]
  while l:n > 0
    let l:level += (a:words[l:n] =~# '^[])}]$') - (a:words[l:n] =~# '^[([{]$')
    if l:level <= 0
      break
    endif
    let l:n -= 1
  endwhile
  return l:n
endfunction

" Whether at, where the list of an instance name opens, stands in a begin of the module:
" that is another instance than the one of the same name outside of it.
function! s:in_block(before, header, last, at) abort
  let l:depth = 0
  for [l:line, l:col, l:n] in s:once(function('s:blocks'), [a:before, a:header, a:last])
    if l:line > a:at.line || l:line == a:at.line && l:col > a:at.col
      break
    endif
    let l:depth = l:n
  endfor
  return l:depth > 0
endfunction

" How deep in begin the module is: [line, column, depth] of each change.
function! s:blocks(before, header, last) abort
  let [l:depth, l:above, l:out] = [0, [], []]
  for l:one in matchstrlist(slice(s:bare(a:before), a:header.line - 1, a:last), s:block_words)
    let l:word = l:one.text
    if l:word ==# 'begin' || l:word ==# 'end'
      let l:depth = max([0, l:depth + (l:word ==# 'begin' ? 1 : -1)])
    elseif l:word =~# '^`ifn\=def\>'
      call add(l:above, l:depth)
    elseif l:word =~# '^`els' && !empty(l:above)
      let l:depth = l:above[-1]
    elseif l:word ==# '`endif' && !empty(l:above)
      call remove(l:above, -1)
    endif
    if l:depth != (empty(l:out) ? 0 : l:out[-1][2])
      call add(l:out, [a:header.line + l:one.idx, l:one.byteidx + strlen(l:word), l:depth])
    endif
  endfor
  return l:out
endfunction
let s:block_words = '\%#=1\C"\%(\\.\|[^"\\]\)*"\|//.*\|/\*.\{-}\*/\|\\\S\+\|`\w\+\|[.$]\@<!\<\%(begin\|end\)\>'

" The connections from at on, up to the end of the list (whole) or of the branch
" it opens in: per port the net (names), v:null when that is not the same in every
" configuration; those that stand in an `ifdef of their own (inside); and the place
" behind the `endif of that branch (next).
function! s:pins(before, at) abort
  let l:reader = s:reader(a:before, a:at, len(a:before), s:list_words)
  let [l:names, l:open, l:level, l:port, l:whole, l:inside, l:next] = [{}, [], 0, '', 0, {}, {}]
  while 1
    let l:word = s:next(l:reader)
    if empty(l:word)
      break
    elseif !l:level && empty(l:open) && l:word =~# '^`\%(els\|endif\)'
      let l:n = 1
      while !empty(l:word) && l:n
        let l:n -= l:word ==# '`endif'
        let l:word = l:n ? s:next(l:reader) : l:word
        let l:n += l:word =~# '^`ifn\=def\>'
      endwhile
      let l:next = empty(l:word) ? {} : s:place(a:before, a:at.uri, l:reader)
      break
    elseif l:word =~# '^/[/*]'
      continue
    elseif l:word =~# '^[])}]$'
      let l:level -= 1
      if l:level < 0
        let l:whole = 1
        break
      elseif !l:level
        let l:port = ''
        continue
      endif
    elseif l:level
      let l:level += l:word =~# '^[([{]$'
    elseif l:word =~# '^[([{]$'
      let l:level = 1
      if !empty(l:port)
        let l:names[l:port] = ''
      endif
      continue
    elseif l:word =~# '^`ifn\=def\>'
      call add(l:open, {'above': l:names, 'branches': []})
      let l:names = {}
    elseif l:word =~# '^`\%(els\|endif\)'
      call add(l:open[-1].branches, l:names)
      let l:names = {}
      let l:open[-1].else = get(l:open[-1], 'else') || l:word ==# '`else'
      if l:word ==# '`endif'
        let l:last = remove(l:open, -1)
        let l:here = s:same_nets(l:last.branches + (l:last.else ? [] : [{}]))
        call extend(l:inside, l:here)
        let l:names = extend(l:last.above, l:here)
      endif
    elseif l:word[0] ==# '.' || l:port ==# '.'
      let l:port = l:word ==# '.' ? '.' : substitute(l:word, '^\.', '', '')
      if l:port !=# '.'
        let l:names[l:port] = l:port
      endif
    else
      let l:port = ''
    endif
    if l:level && !empty(l:port)
      let l:names[l:port] .= l:word
    endif
  endwhile
  return {'names': l:names, 'whole': l:whole, 'inside': l:inside, 'next': l:next}
endfunction

" The ports of all branches, v:null for one that has not the same net in each.
function! s:same_nets(branches) abort
  let l:out = {}
  for l:names in a:branches
    for l:port in keys(l:names)
      let l:out[l:port] = empty(filter(copy(a:branches), 'get(v:val, l:port, v:null) isnot l:names[l:port]')) ? l:names[l:port] : v:null
    endfor
  endfor
  return l:out
endfunction

" The connections of a list that opens in one branch or more: s:pins() of its head and
" of what stands behind each `endif that closes one of these branches, at most closes.
function! s:parts(before, at, closes) abort
  let l:out = [s:once(function('s:pins'), [a:before, a:at])]
  while len(l:out) <= a:closes && !empty(l:out[-1].next)
    call add(l:out, s:once(function('s:pins'), [a:before, l:out[-1].next]))
  endwhile
  return l:out
endfunction

" Whether what stands in the branches one and what stands in other exclude each other.
function! s:never_both(one, other) abort
  let l:there = flattennew(map(copy(a:other), 'v:val.if'))
  return !empty(filter(flattennew(map(copy(a:one), 'v:val.if')),
        \ {_, c -> index(l:there, c =~# '^`ifdef' ? '`ifndef' . c[6:] : '`ifdef' . c[7:]) >= 0}))
endfunction

" inst with what its other `ifdef branches have: off, the ports they connect; same, the
" ports with one net in every configuration; twice, the connections of each complete
" instance of the same name; head, per port that stands in the branches that its list
" opens in the conditions of these; unlike, why nothing new can be right for each of its
" heads; if, the conditions around the whole of it; differ, given, shaky and below, see
" s:compare(); cut, whether synthesis leaves the instance out, and not the whole module.
function! s:with_branches(before, data, inst) abort
  let l:out = extend({'off': [], 'same': {}, 'twice': [], 'head': {}, 'unlike': '',
        \ 'cut': s:cut(a:before, a:data.header, a:inst.open)}, a:inst)
  " (The server does not tell a connection in an `ifdef of an `ifdef that is off.)
  let l:if = match(a:before, '`ifn\=def\>', a:inst.open.line - 1)
  if l:if >= 0 && l:if <= match(a:before, s:to_semicolon, a:inst.open.line - 1)
    let l:now = map(copy(a:inst.bindings), 'v:val.name')
    let l:inside = keys(s:once(function('s:pins'), [a:before, a:inst.open]).inside)
    let l:out.off = uniq(sort(l:out.off + map(filter(l:inside, 'index(l:now, v:val) < 0'), '"." . v:val')))
  endif
  let l:in = s:open_at(a:before, a:inst.open)
  let l:closes = empty(l:in) ? 0 : s:common(a:before, a:inst.open, len(a:before), s:list_words).closes
  let l:out.if = flattennew(map(slice(l:in, 0, len(l:in) - l:closes), 'v:val.if'))
  let l:heads = s:once(function('s:heads'), [a:before, a:data.header, a:data.endModule.line, split(a:inst.path, '\.')[-1]])
  let l:own = filter(copy(l:heads), 'v:val.open.line == a:inst.open.line && v:val.open.col == a:inst.open.col')
  let l:ways = empty(l:own) ? [] : copy(l:own[0].ways)
  call s:compare(a:before, a:data.header, l:out, l:ways)
  if !empty(filter(copy(l:heads), 'v:val.split'))
    let l:out.unlike = ' has an `ifdef between its name and its list, connect each by hand'
    return l:out
  endif
  if (empty(l:own) || l:own[0].lone) && empty(l:out.off)
    return l:out
  endif
  let l:parts = s:parts(a:before, a:inst.open, l:closes)
  let l:branches = [l:parts]
  for l:head in empty(l:own) ? [] : filter(copy(l:heads), 'v:val isnot l:own[0]')
    let l:there = s:once(function('s:pins'), [a:before, l:head.open])
    let l:n = 0
    while l:n < len(l:head.in) && l:n < len(l:own[0].in) && l:head.in[l:n] == l:own[0].in[l:n]
      let l:n += 1
    endwhile
    if !l:there.whole && l:n < len(l:head.in) && l:n < len(l:own[0].in) && l:n >= len(l:own[0].in) - l:closes
          \ && l:head.in[l:n].id == l:own[0].in[l:n].id
      call add(l:branches, s:parts(a:before, l:head.open, len(l:head.in) - len(l:own[0].in) + l:closes))
      let l:ways += l:head.ways
    elseif l:n < len(l:head.in) && !empty(l:own[0].in) && (s:never_both(l:head.in, l:own[0].in)
          \ || !s:in_block(a:before, a:data.header, a:data.endModule.line, l:head.open))
      " (One of its name that can be there beside it is in a generate block.)
      call add(l:out.twice, l:there.names)
    endif
  endfor
  call s:compare(a:before, a:data.header, l:out, l:ways)
  let l:out.same = s:same_nets(map(copy(l:branches), {_, parts -> s:merged(parts, 'names')}))
  if l:closes && !empty(l:own)
    for l:n in range(min([l:closes, len(l:parts)]))
      let l:if = flattennew(map(l:own[0].in[-l:closes : -l:n - 1], 'v:val.if'))
      call extend(l:out.head, map(copy(l:parts[l:n].names), 'l:if'))
    endfor
    " (The server names what other instances in these branches connect too.)
    let l:off = filter(keys(s:merged(l:parts, 'inside')), 'index(l:out.off, "." . v:val) >= 0')
    for l:part in filter(flattennew(l:branches[1:]), {_, p -> indexof(l:parts, {_, own -> own is p}) < 0})
      let l:off += keys(l:part.names)
    endfor
    let l:out.off = map(uniq(sort(l:off)), '"." . v:val')
  endif
  return l:out
endfunction

" Sets what in inst is not the same in the ways its head can be: unlike; differ, the
" parameters with the instance that they are given to ('*' for those without a name).
" given has all the texts for each; shaky, for each the names in them that do not mean
" the same in every configuration; below, whether a defparam goes further down.
function! s:compare(before, header, inst, ways) abort
  let l:who = split(a:inst.path, '\.')[-1]
  if !empty(filter(copy(a:ways), 'v:val.type ==# "`" || v:val.type !=# a:ways[0].type'))
        \ || !empty(a:ways) && a:ways[0].type[0] ==# '`' && s:is_shaky(a:before, a:header, a:ways[0].type . '?', a:inst.if)
    let a:inst.unlike = ' is another module in another `ifdef branch, connect each by hand'
  endif
  call extend(a:inst, {'differ': {}, 'given': {}, 'shaky': {}, 'below': ''})
  for l:way in empty(a:ways) ? [{'params': s:overrides(a:inst)}] : a:ways
    for [l:name, l:text] in items(l:way.params)
      let a:inst.given[l:name] = get(a:inst.given, l:name, []) + [l:text]
      if !empty(filter(copy(a:ways), 'get(v:val.params, l:name, v:null) isnot# l:text'))
        let a:inst.differ[l:name] = l:who
      endif
    endfor
  endfor
  let l:in = s:scope(a:before, a:header)
  for l:one in get(l:in.items, 'defparam', [])
    let l:path = split(substitute(l:one.path, '\[[^]]*\]', '', 'g'), '\.')
    let l:known = l:one.path !~# '[`\\]'
    if l:known && index(l:path, l:who) < 0
      continue
    endif
    let l:name = l:known && len(l:path) == 2 && l:path[0] ==# l:who ? l:path[1] : '*'
    let a:inst.given[l:name] = get(a:inst.given, l:name, []) + [l:one.text]
    if !s:always(l:in, l:one)
      let a:inst.differ[l:name] = l:who
    endif
    if l:name ==# '*' && (has_key(a:inst.differ, '*') || !empty(s:names(l:one.text)))
      let a:inst.below = l:who
    endif
  endfor
  for [l:name, l:texts] in items(a:inst.given)
    let l:names = filter(flattennew(map(copy(l:texts), 's:names(v:val)')), 's:is_shaky(a:before, a:header, v:val, a:inst.if)')
    if !empty(l:names)
      let a:inst.shaky[l:name] = l:names
    endif
  endfor
endfunction

function! s:overrides(inst) abort
  let l:out = {}
  for l:p in filter(copy(a:inst.params), '!empty(v:val.override)')
    let l:out[l:p.name] = l:p.override
  endfor
  return l:out
endfunction

" What the module of inst gives on to the instance child in it.
function! s:hand_down(before, inst, child) abort
  if !empty(a:inst.below)
    call extend(a:child, {'below': a:inst.below, 'differ': extend({'*': a:inst.below}, a:child.differ)})
  endif
  " (What is shaky in the child from here on is so in the topmost instance, by.)
  let [l:own, a:child.shaky, a:child.by] = [a:child.shaky, {}, get(a:inst, 'by', split(a:inst.path, '\.')[-1])]
  for [l:name, l:texts] in items(a:child.given)
    let l:who = s:depends(a:before, a:inst, a:inst.differ, join(l:texts))
    call extend(a:child.differ, empty(l:who) ? {} : {l:name: l:who}, 'keep')
    for [l:from, l:names] in items(a:inst.shaky)
      if !empty(s:depends(a:before, a:inst, {l:from: '?'}, join(l:texts)))
        let a:child.shaky[l:name] = get(a:child.shaky, l:name, []) + l:names
      endif
    endfor
  endfor
  " (No port above can be written with a name from in here.)
  call extend(a:child.differ, map(l:own, {-> split(a:child.path, '\.')[-1]}), 'keep')
endfunction

" '' when the text of a type or a value in the module of inst is proved to be the same
" for any value of the parameters in differ, else the instance that these belong to.
" Proved are constants, `pkg::name`, a parameter that is not in differ and a localparam
" or a type of the module, when what these are made from is proved too.
function! s:depends(before, inst, differ, text) abort
  let [l:todo, l:seen] = [empty(a:differ) ? [] : s:names(a:text), {}]
  while !empty(l:todo)
    let l:word = remove(l:todo, 0)
    let l:name = substitute(l:word, '@$', '', '')
    let l:one = s:once(function('s:of_module'), [a:before, a:inst.module, l:name])
    if has_key(l:seen, l:name) || empty(l:one) && l:name !=# l:word
      continue
    endif
    let l:seen[l:name] = 1
    if empty(l:one) || l:one.label || has_key(a:differ, l:name) || has_key(a:differ, '*') && indexof(a:inst.params, 'v:val.name ==# l:name') >= 0
      return get(a:differ, l:name, get(a:differ, '*', values(a:differ)[0]))
    endif
    let l:todo += s:names(s:is_given(a:inst, l:name) ? l:one.type : l:one.text)
  endwhile
  return ''
endfunction

function! s:is_given(inst, name) abort
  return (has_key(a:inst.given, a:name) || has_key(a:inst.given, '*')) && indexof(a:inst.params, 'v:val.name ==# a:name') >= 0
endfunction

" The name in text that the module of inst itself declares in another way in another
" `ifdef branch, else ''.
function! s:own_split(before, inst, text) abort
  let [l:todo, l:seen] = [s:names(a:text), {}]
  if empty(filter(copy(s:once(function('s:modules'), [a:before, a:inst.module])), 'v:val[1].touched || v:val[2].touched'))
    return ''
  endif
  while !empty(l:todo)
    let l:name = remove(l:todo, 0)
    let l:one = has_key(l:seen, l:name) || s:is_given(a:inst, l:name) ? {} : s:once(function('s:of_module'), [a:before, a:inst.module, l:name])
    let l:seen[l:name] = 1
    if get(l:one, 'split')
      return l:name
    endif
    let l:todo += get(l:one, 'label', 1) ? [] : s:names(l:one.text)
  endwhile
  return ''
endfunction

" Why the width of a port of inst is not the same in each configuration, else ''.  What
" the wire (width) is written with may be another value there.
function! s:other_width(before, inst, port, width) abort
  let l:kept = split(a:width.text, '\W\+')
  let l:shaky = filter(copy(a:inst.shaky), {_, names -> indexof(names, {_, n -> index(l:kept, n) < 0}) >= 0})
  let l:who = s:depends(a:before, a:inst, extend(map(l:shaky, {-> get(a:inst, 'by', split(a:inst.path, '\.')[-1])}), a:inst.differ), a:port.decl)
  if !empty(l:who)
    return l:who . ' has other parameters in another `ifdef branch, connect each by hand'
  endif
  let l:own = s:own_split(a:before, a:inst, a:port.decl)
  return empty(l:own) ? '' : split(a:inst.path, '\.')[-1] . ' has another ' . l:own . ' in another `ifdef branch of its module, connect each by hand'
endfunction

" The names in a type or a value, `pkg::name` as `pkg@`; ` when it has something else.
function! s:names(text) abort
  " (The name in front of a `;` of a struct is that of a member.)
  let l:text = a:text =~# '\C\<\%(struct\|union\)\>' && a:text !~# '\C\<endfunction\>' ? substitute(a:text, '\h\w*\ze\%(\[[^]]*\]\)*;', '', 'g') : a:text
  let l:out = map(matchstrlist([l:text], '\C"\%(\\.\|[^"\\]\)*"\|''\s*[sS]\=[bodhBODH]\s*[[:alnum:]_?]\+\|\.\s*\h[[:alnum:]_$]*\|[$[:digit:]][[:alnum:]_$.]*\|'
        \ . '\h[[:alnum:]_$]*\%(\_s*::\_s*\h[[:alnum:]_$]*\)*\|::\|\\\S\+\|`\w*'), 'v:val.text')
  return uniq(sort(filter(map(l:out, {_, w -> w ==# '::' ? '`' : w =~# '::' ? matchstr(w, '^[[:alnum:]_$]*') . '@' : substitute(s:plain_name(w), '^\\.*', '`', '')}),
        \ 'v:val =~# "^[[:alpha:]_`]" && index(s:type_words, v:val) < 0')))
endfunction
let s:type_words = split('localparam parameter typedef logic reg wire tri var bit byte int integer shortint longint time signed unsigned struct union enum packed type if else for foreach while do repeat break continue return case casez casex endcase default unique priority inside begin end function endfunction automatic static void const input output inout ref')

" `\name ` is the same as `name`.
function! s:plain_name(word) abort
  return substitute(a:word, '^\\\(\h\w*\)$', '\1', '')
endfunction

" What name is in the module, see s:item(), {} when it is not declared there.  When it is
" not the same in every configuration its text is ` and label is set; split when that is
" because of several texts.
function! s:declared(before, in, name) abort
  let l:all = filter(copy(s:items(a:in, a:name)), '!s:never_both([v:val], [a:in])')
  if !empty(l:all) && !empty(a:in.name)
    if !has_key(a:in, 'begin')
      let l:n = match(a:before, '\C\<begin\>', a:in.from.line - 1)
      let a:in.begin = l:n < 0 ? v:numbermax : l:n + 1
    endif
    call filter(l:all, 'v:val.at.line < a:in.begin || !s:in_block(a:before, a:in.from, a:in.to, v:val.at)')
  endif
  if empty(l:all)
    return {}
  endif
  let l:split = l:all[0].text =~# '`\%(\W\|$\)' || !empty(filter(copy(l:all), 'v:val.text !=# l:all[0].text'))
  return l:split || len(l:all) == 1 && !s:always(a:in, l:all[0]) ? extend({'text': '`', 'label': 1, 'split': l:split}, l:all[0], 'keep') : l:all[0]
endfunction

" Whether a declaration is there in each configuration that has the module.
function! s:always(in, one) abort
  return empty(filter(copy(a:one.if), 'index(a:in.if, v:val) < 0'))
endfunction

" The same for a module by its name, in any file.
function! s:of_module(before, module, name) abort
  let l:all = []
  for [l:text, l:in, l:outside] in s:once(function('s:modules'), [a:before, a:module])
    let l:one = s:declared(l:text, l:in, a:name)
    if empty(l:one) && a:name[0] !=# '`' && !has_key(l:in.items, '*')
      " (One of the file itself, when that is made from no other name.)
      let l:one = s:declared(l:text, extend({'if': l:in.if}, l:outside, 'keep'), a:name)
      let l:one = empty(l:one) || s:names(l:one.text) !=# (l:one.text =~# '\<' . a:name . '$' ? [a:name] : []) ? {} : l:one
    endif
    call add(l:all, l:one)
  endfor
  return empty(l:all) || !empty(filter(copy(l:all), 'empty(v:val) || v:val.text !=# l:all[0].text')) ? {} : l:all[0]
endfunction

" The modules or packages of this name that the server knows, each [text of its file,
" scope, that of the file].
function! s:modules(before, module) abort
  let l:reply = cavim#lsp#rpc('workspace/symbol', {'query': a:module}, {'handleError': 0})
  let l:found = get(l:reply, 'result', [])
  let l:found = type(l:found) == v:t_list ? filter(copy(l:found), '(v:val.kind == 2 || v:val.kind == 4) && v:val.name ==# a:module') : []
  let l:out = []
  for l:file in uniq(sort(map(l:found, 'cavim#lsp#fname_from_uri(v:val.location.uri)')))
    let l:bnr = cavim#lsp#file_bufnr(l:file)
    let l:lines = l:bnr > 0 && bufloaded(l:bnr) ? getbufline(l:bnr, 1, '$') : filereadable(l:file) ? cavim#lsp#file_lines(l:file) : []
    let l:lines = l:lines ==# a:before ? a:before : l:lines
    let l:all = s:once(function('s:scopes'), [l:lines])
    let l:out += map(filter(l:all[1:], 'v:val.name ==# a:module'), '[l:lines, v:val, l:all[0]]')
  endfor
  return l:out
endfunction

" Whether a name is not proved to mean the same in every configuration that has the
" conditions if in the module with this header.  Proved are, in a file with `ifdef, what
" the module or the file declares once and outside of them, `pkg::name` and a name from a
" package that is always imported, when what these are made from is proved too.  (What
" only an `include can have, and a macro that the file does not define, count as the same.)
function! s:is_shaky(before, header, name, if) abort
  return s:once(function('s:read_shaky'), [a:before, a:header, a:name, a:if])
endfunction

function! s:read_shaky(before, header, name, if) abort
  let [l:in, l:outside] = [s:scope(a:before, a:header), s:once(function('s:scopes'), [a:before])[0]]
  if !l:in.touched && !l:outside.touched
    return 0
  endif
  let [l:in, l:outside] = map([l:in, l:outside], {_, v -> extend({'if': l:in.if + a:if}, v, 'keep')})
  let l:all = get(l:in.items, '*', []) + get(l:outside.items, '*', [])
  let l:some = filter(copy(l:all), '!s:always(l:in, v:val) && !s:never_both([v:val], [l:in])')
  let l:all = filter(copy(l:all), 's:always(l:in, v:val)')
  let [l:todo, l:seen] = [[a:name], {}]
  while !empty(l:todo)
    let l:word = remove(l:todo, 0)
    let l:name = substitute(l:word, '[@?]$', '', '')
    if has_key(l:seen, l:word)
      continue
    endif
    let l:seen[l:word] = 1
    let l:one = s:declared(a:before, l:in, l:name)
    let l:one = empty(l:one) ? s:declared(a:before, l:outside, l:name) : l:one
    if !empty(l:one)
      if l:one.text ==# '`' || l:in.lost || l:word =~# '@$'
        return 1
      endif
      " (A macro in front of an instance has the name of its module.)
      let l:todo += l:word =~# '^`.*?$' ? map(s:names(l:one.text), 'v:val =~# "\\w$" ? v:val . "?" : v:val') : get(l:one, 'names', s:names(l:one.text))
    elseif l:name ==# '`' || l:name =~# '^\h' && (l:word =~# '?$' ? indexof(l:some, 's:brings(a:before, v:val, l:name)') >= 0
          \ : l:word ==# l:name && indexof(l:all, 's:brings(a:before, v:val, l:name) == 1') < 0)
      let l:type = l:word ==# l:name && !l:in.lost ? s:net_type(a:before, l:in, l:name) : ''
      if empty(l:type)
        return 1
      endif
      let l:todo += s:names(l:type)
    endif
  endwhile
  return 0
endfunction

" The type text of a net or port of the module that one line declares, outside of any `ifdef
" and with a keyword or `pkg::type` in front; else ''.  Refused too when another line may
" declare the name.
function! s:net_type(before, in, name) abort
  let l:lines = map(slice(a:in.lines, a:in.first - 1, a:in.to), 's:code(v:val)')
  let l:may = '\C\%(^\|,\|\%(\<\%(assign\|return\|else\|begin\)\)\@10<!\w\@<=\s\+\|[])}]\)\s*\<' . a:name . '\>\s*\%(\[[^]]*\]\s*\)*\%([;,=()]\|$\)'
  let l:n = match(l:lines, l:may)
  if l:n < 0 || match(l:lines, l:may, l:n + 1) >= 0 || !s:always(a:in, {'if': flattennew(map(copy(s:open_at(a:before, {'line': a:in.first + l:n, 'col': 0})), 'v:val.if'))})
    return ''
  endif
  let l:found = matchlist(l:lines[l:n], '\C\%(^\|[(;,]\)\s*\(\%(' . s:net_words . '\)\%([^][(){}=,;`]\|\[[^]`]*\]\)*\)\<' . a:name . '\>\s*\(\%(\[[^]`]*\]\s*\)*\)\([;,=)]\|$\)')
  return empty(l:found) || empty(l:found[3]) && get(l:lines, l:n + 1, '') !~# '^\s*[),;]' ? '' : l:found[1] . l:found[2]
endfunction
let s:net_words = '\%(input\|output\|inout\|wire\|tri\|logic\|reg\|bit\|var\|byte\|int\|integer\)\>\|\h\w*\s*::'

" Whether an import of all names or an `include has this one: 2 when that is not known, as
" for a macro.  (The text may declare a name that an `include would have to have.)
function! s:brings(before, import, name) abort
  if a:import.text ==# '`include'
    let l:lines = s:bare(a:before)
    let l:there = '\C\%(^\|,\|\w\s\|[])}]\)\s*' . a:name . '\>'
    let l:n = match(l:lines, l:there)
    while l:n >= 0 && s:code(l:lines[l:n]) !~# l:there
      let l:n = match(l:lines, l:there, l:n + 1)
    endwhile
    return l:n < 0 ? 1 : 2
  endif
  let l:found = s:once(function('s:modules'), [a:before, matchstr(a:import.text, '^\h\w*\ze::')])
  return indexof(l:found, {_, v -> !empty(s:items(v[1], a:name))}) >= 0 ? 1
        \ : empty(l:found) || indexof(l:found, {_, v -> indexof(get(v[1].items, '*', []), 'v:val.text[0] ==# "`"') >= 0}) >= 0 ? 2 : 0
endfunction

" The text without comments and strings of several lines, see s:blanked().
function! s:bare(before) abort
  return s:once(function('s:scopes'), [a:before])[0].lines
endfunction

" The scope of the module whose header ends at header.
function! s:scope(before, header) abort
  let l:found = filter(s:once(function('s:scopes'), [a:before])[1:], 'v:val.from.line <= a:header.line && a:header.line <= v:val.to')
  return empty(l:found) ? s:new_scope('', a:header, a:before, []) : l:found[-1]
endfunction

" name; from and to, its last line; the conditions around it (if); the places of the
" declarations in it (decls) and what these declare, as far as somebody asked for the name
" (items, asked), see s:item(); how many `ifdef begin in it (touched); whether the end of a
" function in it was not found (lost).
function! s:new_scope(name, from, lines, if) abort
  return {'name': a:name, 'from': a:from, 'first': a:from.line, 'to': len(a:lines), 'if': a:if, 'lines': a:lines,
        \ 'decls': [], 'items': {}, 'asked': {}, 'touched': 0, 'lost': 0}
endfunction

" text without what goes on from one line to the next, a comment or a string: all the rest
" stays at its place.
function! s:blanked(text) abort
  let [l:out, l:n] = [copy(a:text), match(a:text, '/\*\|\\$')]
  while l:n >= 0
    let [l:open, l:col, l:_] = matchstrpos(l:out[l:n], s:goes_on)
    if l:col < 0
      let l:n = match(l:out, '/\*\|\\$', l:n + 1)
      continue
    endif
    let l:close = l:open[0] ==# '"' ? '^\%(\\.\|[^"\\]\)*"' : '\*/'
    let l:last = match(l:out, l:close, l:n + 1)
    let l:last = l:last < 0 ? len(l:out) - 1 : l:last
    " (A `define goes on behind its string.)
    let l:rest = l:open[0] ==# '"' ? '\' : ''
    let l:out[l:n] = strpart(l:out[l:n], 0, l:col) . (l:open[0] ==# '"' ? '""\' : '')
    for l:i in range(l:n + 1, l:last - 1)
      let l:out[l:i] = l:rest
    endfor
    if l:last > l:n
      let l:col = matchend(l:out[l:last], l:close)
      let l:out[l:last] = l:col < 0 ? '' : repeat(' ', l:col) . strpart(l:out[l:last], l:col)
    endif
    let l:n = match(l:out, '/\*\|\\$', l:last > l:n ? l:last : l:n + 1)
  endwhile
  return l:out
endfunction
let s:goes_on = '^\%([^"/\\]\|"\%(\\.\|[^"\\]\)*"\|/\*.\{-}\*/\|/[*/]\@!\|\\\S*\)*\zs\%(/\*\%(.*\*/\)\@!.*\|"\%(\\.\|[^"\\]\)*\\$\)'

" The modules, packages and interfaces in a text, see s:new_scope(), the first one for what
" stands outside of them, which has the branches that are open behind each directive too
" (branches).  Not what stands in a class, a function or a task.
function! s:scopes(before) abort
  let l:lines = s:blanked(a:before)
  let l:outside = extend(s:new_scope('', {'uri': '', 'line': 1, 'col': 0}, l:lines, []), {'branches': [{'line': 0, 'col': 0, 'open': []}]})
  let [l:out, l:in, l:open, l:skip, l:to] = [[l:outside], l:outside, [], {}, {'line': 0, 'col': 0}]
  for l:one in matchstrlist(l:lines, s:scope_words)
    let l:word = l:one.text
    let l:at = {'uri': '', 'line': l:one.idx + 1, 'col': l:one.byteidx + strlen(l:word)}
    " (Vim goes through all lines of an :if, so the words that a file has most of leave first.)
    if has_key(s:declares_one, l:word) && empty(l:skip) && l:at.line > l:to.line
      call add(l:in.decls, {'word': l:word, 'at': l:at, 'open': copy(l:open)})
      continue
    elseif l:word =~# '^`\%(ifn\=def\|els\|endif\)'
      let l:last = get(l:open, -1, {})
      let l:in.touched += l:word =~# '^`if' || l:word =~# '^`els' && has_key(l:last, 'guard')
      let l:above = l:word =~# '^`if' ? {'line': l:at.line, 'col': l:one.byteidx} : get(l:last, 'above', {})
      call s:branch(l:open, l:word)
      if !empty(l:open) && l:word !=# '`endif'
        call extend(l:open[-1], {'above': l:above, 'from': l:at})
      endif
      call add(l:outside.branches, {'line': l:at.line, 'col': l:at.col, 'open': copy(l:open)})
      if !empty(get(l:skip, 'branch', [])) && indexof(l:open, '[v:val.id, v:val.at] == l:skip.branch') < 0
        " (What has no end in its branch.)
        let l:skip = {}
      endif
      continue
    endif
    if l:word =~# '^\%(["\\]\|//\|/\*\)' || l:at.line < l:to.line || l:at.line == l:to.line && l:at.col <= l:to.col
      continue
    elseif l:word =~# '^`define\>'
      while l:word =~# '\\$' && l:at.line < len(l:lines)
        let l:word = l:word[:-2] . ' ' . l:lines[l:at.line]
        let l:at.line += 1
      endwhile
      let l:to = extend({'col': strlen(l:lines[l:at.line - 1])}, l:at, 'keep')
      let [l:name, l:text] = matchlist(l:word, '^`define\s\+\(\w*\)\(.*\)')[1:2]
      let l:text = substitute(l:text, '//.*\|/\*.\{-}\*/', ' ', 'g')
      call s:add(l:outside, '`' . l:name, {'text': l:text, 'label': 0}, l:open, l:outside.from)
      if l:in is l:outside && l:text !~# '\S' && get(l:open, -1, {'if': []}).if ==# ['`ifndef ' . l:name]
        " (A file that is read once.)
        let l:open[-1].guard = 1
        let l:in.touched -= 1
      endif
    elseif l:word =~# '^end\%(module\|interface\|package\|program\)$'
      let [l:in.lost, l:skip] = [l:in.lost || !empty(l:skip), {}]
      let l:n = len(l:out) - 1
      while l:n > 0 && l:out[l:n].decls is l:in.decls
        let l:out[l:n].to = l:at.line
        let l:n -= 1
      endwhile
      let l:in = l:outside
    elseif !empty(l:skip)
      if l:word ==# l:skip.end
        let l:skip.of.last = l:at.line
        let l:skip = {}
      endif
    elseif l:word[0] ==# '`'
      if l:word ==# '`include' || indexof(get(l:outside.items, l:word, []), {_, v -> v.text =~# '\C\<' . s:declares . '\>'}) >= 0
        " (Which names it declares is not told.)
        call s:add(l:in, '*', {'text': l:word ==# '`include' ? l:word : '`', 'label': 1}, l:open, l:at)
      endif
    elseif l:word =~# '^\%(import\|export\|defparam\)$'
      let l:to = s:item(l:in, {'word': l:word, 'at': l:at, 'open': copy(l:open)})
    elseif has_key(s:declares_one, l:word)
      call add(l:in.decls, {'word': l:word, 'at': l:at, 'open': copy(l:open)})
    elseif l:word =~# '^\%(\%(macro\)\=module\|interface\|package\|program\)$'
      if l:word ==# 'interface' && (l:in isnot l:outside || s:until(l:lines, l:at) =~# '\C\<virtual\s\+interface$'
            \ || strpart(l:lines[l:one.idx], l:at.col) =~# '^\s\+class\>')
        continue
      endif
      let l:in = s:module(l:lines, l:at, l:open, l:in)
      call add(l:out, l:in)
    elseif l:word !~# '^end' && s:until(l:lines, l:at) !~# '\C\<\%(with\|extern\|pure\)\s\+\%(virtual\s\+\)\=\%(function\|task\)$\|\<typedef\s\+\%(interface\s\+\)\=class$'
      let l:skip = {'end': 'end' . l:word, 'of': {'word': l:word, 'at': l:at, 'open': copy(l:open)},
            \ 'branch': empty(l:open) ? [] : [l:open[-1].id, l:open[-1].at]}
      call add(l:in.decls, l:skip.of)
    endif
  endfor
  return l:out
endfunction
let s:declares_one = {'localparam': 1, 'parameter': 1, 'typedef': 1, 'enum': 1}
let s:declares = '\%(localparam\|parameter\|typedef\|enum\|import\|export\|defparam\)'
let s:scope_words = '\%#=1\C"\%(\\.\|[^"\\]\)*"\|//.*\|/\*.\{-}\*/\|\\\S\+\|`define\>.*\|`\%(ifn\=def\|elsif\)\s\+\w\+\|`\w\+\|\<\%('
      \ . '\%(end\)\=\%(module\|interface\|package\|program\|class\|function\|task\)\|macromodule\|' . s:declares . '\)\>'
let s:item_words = s:words . '\|\h[[:alnum:]_$]*\%(\s*::\s*\h[[:alnum:]_$]*\)*\|[=!<>]=\+\|[$.[:digit:]''][[:alnum:]_$.]\+\|[^[:space:]]'

" The text up to at with the words in front of it on the lines above.
function! s:until(lines, at) abort
  return join(map(slice(a:lines, max([0, a:at.line - 4]), a:at.line - 1), 's:code(v:val)') + [strpart(a:lines[a:at.line - 1], 0, a:at.col)])
endfunction

" The scope that the keyword before at begins.  in: that before it, which goes on when it
" is the same module with another header.
function! s:module(lines, at, open, in) abort
  let l:reader = s:reader(a:lines, a:at, len(a:lines), s:item_words)
  let l:name = s:next(l:reader)
  while l:name =~# '^\%(/[/*]\|automatic$\|static$\)'
    let l:name = s:next(l:reader)
  endwhile
  let l:out = s:new_scope(s:plain_name(l:name), a:at, a:lines, flattennew(map(copy(a:open), 'v:val.if')))
  if !empty(a:in.name) && a:in.name ==# l:out.name
    let l:out = extend({'from': a:at, 'if': l:out.if}, a:in, 'keep')
  endif
  let [l:word, l:import] = [s:next(l:reader), 0]
  while l:word =~# '^\%(/[/*]\|`\)' || l:word ==# 'import' || l:import
    let l:import = l:word ==# 'import' || l:import && l:word !~# '^;\=$'
    let l:word = s:next(l:reader)
  endwhile
  if l:word ==# '#' && s:next(l:reader) ==# '('
    " (The first parameters may have no keyword.)
    call add(l:out.decls, {'word': 'parameter', 'at': s:place(a:lines, '', l:reader), 'open': copy(a:open)})
  endif
  return l:out
endfunction

function! s:add(in, name, one, open, at) abort
  let a:in.items[a:name] = get(a:in.items, a:name, []) + [extend(a:one, {'if': flattennew(map(copy(a:open), 'v:val.if')), 'at': a:at, 'line': a:at.line}, 'keep')]
endfunction

" All declarations of name in the scope, see s:item().  Only those are read that may have
" the name: a file can have thousands that nobody asks for.
function! s:items(in, name) abort
  let l:there = '\C\<' . a:name . '\>'
  let l:n = has_key(a:in.asked, a:name) || a:name !~# '^\h' ? -1 : match(a:in.lines, l:there, a:in.first - 1)
  let a:in.asked[a:name] = 1
  while l:n >= 0 && l:n < a:in.to
    if a:in.lines[l:n] =~# '\%(^\|[[:alnum:]_$)}\],{/\\]\)\s*' . l:there
      call s:read_items(a:in, l:n + 1)
    endif
    let l:n = match(a:in.lines, l:there, l:n + 1)
  endwhile
  return get(a:in.items, a:name, [])
endfunction

" Reads the declarations that begin in this line and the last one above it.
function! s:read_items(in, line) abort
  if has_key(a:in.asked, a:line)
    return
  endif
  let a:in.asked[a:line] = 1
  let [l:n, l:to] = [0, len(a:in.decls)]
  while l:n < l:to
    let l:mid = (l:n + l:to) / 2
    let [l:n, l:to] = a:in.decls[l:mid].at.line > a:line ? [l:n, l:mid] : [l:mid + 1, l:to]
  endwhile
  let l:from = l:n - 1
  while l:from > 0 && (a:in.decls[l:from].at.line == a:line || a:in.decls[l:from].word ==# 'enum')
    let l:from -= 1
  endwhile
  let l:end = {'line': 0, 'col': 0}
  for l:one in l:from < 0 ? [] : a:in.decls[l:from : l:n - 1]
    if !has_key(l:one, 'end') && l:one.word =~# 'param' && l:one.at.line < a:line
      " (A table can be long.)
      let l:last = strpart(a:in.lines[l:one.at.line - 1], l:one.at.col) =~# s:to_semicolon ? l:one.at.line : match(a:in.lines, s:to_semicolon, l:one.at.line) + 1
      if l:last && l:last < a:line
        continue
      endif
    endif
    if !has_key(l:one, 'end')
      " (An enum in a typedef is read with that.)
      let l:inside = l:one.at.line < l:end.line || l:one.at.line == l:end.line && l:one.at.col < l:end.col
      let l:one.end = l:inside ? l:end : s:item(a:in, l:one)
    endif
    let l:end = l:one.end
  endfor
endfunction

" Adds what the declaration decl, the place at behind its keyword word in the branches
" open, declares in the scope in, for each name: its text, that of its type alone (type),
" whether it is no more than a label of an enum, an import, a function or a class (label),
" the conditions around it (if), the place of the keyword (at) and the line of its `=`.
" Imports of all names are '*', all defparams 'defparam' with their path.  Answers where
" it ends.
function! s:item(in, decl) abort
  let [l:keyword, l:at] = [a:decl.word, a:decl.at]
  if l:keyword =~# '^\%(function\|task\|class\)$'
    return s:routine(a:in, a:decl)
  endif
  let l:reader = s:reader(a:in.lines, l:at, len(a:in.lines), s:item_words)
  let [l:open, l:type, l:level, l:cut] = [copy(a:decl.open), [], 0, 0]
  let [l:piece, l:name, l:equal, l:labels, l:if] = [[], -1, -1, [], []]
  while 1
    let l:word = s:next(l:reader)
    if l:word =~# '^/[/*]'
      continue
    elseif l:word =~# '^`\%(ifn\=def\|els\|endif\)'
      " In the middle of it: the text is not told.
      call s:branch(l:open, l:word)
      let l:cut = !empty(l:piece)
      continue
    endif
    let l:last = empty(l:word) || !l:level && l:word =~# '^\%([])};]\|localparam\|parameter\)$'
    if l:last || !l:level && l:word ==# ','
      let l:text = s:joined(l:piece)
      let l:one = {'text': l:text, 'type': l:text, 'label': 0, 'line': l:equal < 0 ? l:at.line : l:line}
      for l:label in l:labels
        call s:add(a:in, l:label, extend({'label': 1}, l:one, 'keep'), l:if, l:at)
      endfor
      if l:keyword =~# '^\%(im\|ex\)port$' && !empty(l:piece) && l:piece[0][0] !=# '"'
        call s:add(a:in, l:keyword ==# 'export' ? '*' : matchstr(l:text, '\%(\h\w*\|\*\)$'), extend({'text': l:keyword ==# 'export' ? '`' : l:text, 'label': 1}, l:one, 'keep'), l:if, l:at)
      elseif l:keyword ==# 'defparam' && l:equal > 0
        call s:add(a:in, l:keyword, extend({'text': s:joined(l:piece[l:equal + 1 :]), 'path': join(l:piece[: l:equal - 1], '')}, l:one, 'keep'), l:if, l:at)
      elseif l:keyword ==# 'typedef' && l:name >= 0
        call s:add(a:in, l:piece[l:name], l:one, l:if, l:at)
      elseif l:keyword =~# 'param' && l:name >= 0
        let l:type = l:name > 0 ? l:piece[: l:name - 1] : l:type
        let l:one.text = s:joined(l:type + l:piece[l:name + 1 :])
        let l:one.type = l:equal < 0 ? l:one.text : s:joined(l:type + l:piece[l:name + 1 : l:equal - 1])
        call s:add(a:in, l:piece[l:name], l:one, l:if, l:at)
      endif
      if l:last
        let l:to = s:place(a:in.lines, '', l:reader)
        return extend(l:to, {'col': l:to.col - strlen(l:word)})
      endif
      let [l:piece, l:name, l:equal, l:labels, l:if, l:cut] = [[], -1, -1, [], copy(l:open), 0]
      continue
    endif
    let l:if = empty(l:piece) ? copy(l:open) : l:if
    let l:piece += (l:cut ? ['`'] : []) + [s:plain_name(l:word)]
    let l:cut = 0
    if l:word =~# '^[\\[:alpha:]_]' && !l:level && l:equal < 0
      let l:name = len(l:piece) - 1
    elseif l:word =~# '^[\\[:alpha:]_]' && l:level == 1 && l:piece[-2] =~# '^[{,]$' && (l:keyword ==# 'enum' || l:piece[0] ==# 'enum')
      call add(l:labels, l:piece[-1])
    elseif l:word ==# '=' && !l:level && l:equal < 0
      let [l:equal, l:line] = [len(l:piece) - 1, s:place(a:in.lines, '', l:reader).line]
    endif
    let l:level += (l:word =~# '^[([{]$') - (l:word =~# '^[])}]$')
  endwhile
endfunction

" s:item() for a function, a task or a class.  names: those in the function, with a ? when
" they may be its own.  Its text is ` when it is not told: a class, or one with an `ifdef.
function! s:routine(in, decl) abort
  let l:reader = s:reader(a:in.lines, a:decl.at, len(a:in.lines), s:item_words)
  let [l:name, l:level, l:word] = ['', 0, s:next(l:reader)]
  while !empty(l:word) && (l:level || l:word !~# '^[(;#]$')
    let l:level += (l:word ==# '[') - (l:word ==# ']')
    let l:name = l:level || l:word !~# '^\h' || a:decl.word ==# 'class' && !empty(l:name) ? l:name : l:word
    let l:word = s:next(l:reader)
  endwhile
  let l:text = has_key(a:decl, 'last') && a:decl.word ==# 'function' ? join(slice(a:in.lines, a:decl.at.line - 1, a:decl.last), "\n") : '`ifdef'
  let l:one = {'text': '`', 'type': '', 'label': 1}
  if l:text !~# '`\%(ifn\=def\|els\|endif\|include\)\>'
    let l:text = substitute(l:text, '//[^\n]*\|/\*\_.\{-}\*/', ' ', 'g')
    " (A size or a member is not told by the values of the function.)
    let l:asked = map(matchstrlist([l:text], '\C\%(\$\%(bits\|size\|high\|low\|left\|right\)\|\<type\)\s*(\zs[^()]*\|\<\h\w*\ze\.\h'), 'v:val.text')
    let l:own = '\C\%(\<\%(return\|else\|begin\|case\)\)\@<![[:alnum:]_\]]\_s\+%s\>\_s*[][(),;=]'
    call extend(l:one, {'text': join(split(l:text)), 'names': map(s:names(l:text), 'v:val =~# "^\\h.*@\\@1<!$" ? v:val . "?" : v:val')
          \ + filter(flattennew(map(l:asked, 's:names(v:val)')), {_, v -> l:text !~# printf(l:own, v)})})
  endif
  call s:add(a:in, l:name, l:one, a:decl.open, a:decl.at)
  return a:decl.at
endfunction

" Whether synthesis leaves out what stands at at, and not what stands at from.
function! s:cut(before, from, at) abort
  return s:left_out(a:before, a:at) && !s:left_out(a:before, a:from)
endfunction

function! s:left_out(before, at) abort
  let l:above = filter(copy(s:once(function('s:switches'), [a:before])), 'v:val < a:at.line')
  return cavim#inst#left_out(join(map(l:above[max([0, len(l:above) - 2]) :], 'v:val == a:at.line - 1 ? strpart(a:before[v:val], 0, a:at.col) : a:before[v:val]'), "\n"))
endfunction

" The lines (from 0) with a translate_off or a translate_on.
function! s:switches(before) abort
  let [l:out, l:n] = [[], match(a:before, '\ctranslate_\|synthesis')]
  while l:n >= 0
    let l:out += cavim#inst#switches(a:before[l:n]) ? [l:n] : []
    let l:n = match(a:before, '\ctranslate_\|synthesis', l:n + 1)
  endwhile
  return l:out
endfunction

" Where the connection of end begins, {} without one.
function! s:pin(before, end) abort
  let l:b = a:end.binding
  let l:col = has_key(l:b, 'line') ? match(get(a:before, l:b.line - 1, ''), '\C\.\s*' . a:end.port.name . '\>') : -1
  return l:col < 0 ? {} : {'line': l:b.line, 'col': l:col}
endfunction

" Why the connections of these ends are not there in every configuration or for
" synthesis; '' when they are.  legs: per end the steps down to it, each [text, instance].
" outer: synthesis may leave out both ends together.
function! s:not_always(legs, ends, outer) abort
  let l:cut = []
  for l:i in range(len(a:legs))
    let l:e = a:ends[l:i]
    let [l:before, l:inst] = a:legs[l:i][-1]
    let l:name = split(l:inst.path, '\.')[-1] . '.' . l:e.port.name
    let l:at = s:pin(l:before, l:e)
    if !empty(l:at) && s:holds_ifdef(l:before, l:at)
      return l:name . ' has an `ifdef inside its connection, connect it by hand'
    endif
    let l:steps = map(copy(a:legs[l:i]), 'v:val[1].cut ? split(v:val[1].path, "\\.")[-1] . " stands" . s:region . "connect it by hand" : ""')
    if empty(l:steps[-1]) && !empty(l:at) && s:cut(l:before, l:inst.open, l:at)
      let l:steps[-1] = l:name . (l:e.binding.kind ==# 'named' ? ' is connected' . s:region . 'connect it by hand' : '() stands' . s:region . 'delete it first')
    endif
    let l:inner = filter(a:outer ? l:steps[1:] : copy(l:steps), '!empty(v:val)')
    if !empty(l:inner)
      return l:inner[0]
    endif
    call add(l:cut, l:steps[0])
  endfor
  return index(l:cut, '') < 0 ? '' : join(l:cut, '')
endfunction

" Whether an `ifdef begins or ends between the port name at at and the `)`.
function! s:holds_ifdef(before, at) abort
  let l:reader = s:reader(a:before, a:at, len(a:before), s:list_words)
  let [l:level, l:found] = [0, 0]
  while 1
    let l:word = s:next(l:reader)
    let l:level += (l:word =~# '^[([{]$') - (l:word =~# '^[])}]$')
    if l:word =~# '^`\%(ifn\=def\|els\|endif\)'
      let l:found = 1
    elseif empty(l:word) || l:level < 0 || !l:level && l:word ==# ','
      return 0
    elseif l:level && l:found
      return 1
    elseif !l:level && l:word ==# ')'
      return l:found
    endif
  endwhile
endfunction

" A name in the width of a wire that another `ifdef declares below the place of the
" wire: why the wire is not right there, else ''.
function! s:late(before, data, width) abort
  let l:in = s:scope(a:before, a:data.header)
  for l:name in empty(a:width.after) ? [] : filter(split(substitute(a:width.text, '\w\+::\w\+', '', 'g'), '\W\+'), 'v:val =~# "^\\h"')
    let l:all = copy(s:items(l:in, l:name))
    " (An import of all names has this one only when nothing else has it.)
    let l:all += empty(filter(copy(l:all), 's:always(l:in, v:val)')) ? filter(copy(get(l:in.items, '*', [])), 'v:val.text !=# "`include"') : []
    for l:one in filter(copy(l:all), 'v:val.line > a:width.after.line && !s:always(l:in, v:val)')
      if !s:never_both([l:one], [{'if': s:once(function('s:around_module'), [a:before, a:width.after])}])
            \ && !s:in_block(a:before, l:in.from, l:in.to, l:one.at)
        return l:name . ' is declared in another `ifdef further down, write the wire by hand'
      endif
    endfor
  endfor
  return ''
endfunction

function! s:merged(parts, what) abort
  let l:out = {}
  for l:part in a:parts
    call extend(l:out, l:part[a:what])
  endfor
  return l:out
endfunction

" Where the declarations of a module begin: behind its header, all of it when it
" stands in branches, and behind the imports, timeunit and timeprecision that follow it
" (or a `define).
function! s:body_start(before, header, last) abort
  let l:body = s:common(a:before, a:header, a:last, s:words)
  let l:end = empty(l:body.end) ? a:header : l:body.end
  let l:reader = {'text': join(a:before[l:end.line-1 : a:last-1], "\n"), 'line': l:end.line}
  let [l:pos, l:open, l:off, l:import] = [l:end.col, 0, l:body.off, 0]
  while 1
    let [l:word, l:from, l:pos] = matchstrpos(l:reader.text, '\C^\_s*\zs\%(//[^\n]*\|/\*\_.\{-}\*/\|`\%(ifn\=def\|elsif\)\s\+\w\+\|`e\w\+\|`\%(define\|undef\)\>\%(\\\n\|[^\n]\)*\|\%(import\|timeunit\|timeprecision\)\>\_[^;]*;\)', l:pos)
    if l:from < 0
      break
    elseif cavim#inst#switches(l:word)
      let l:off = cavim#inst#left_out(l:word)
    endif
    let l:open += (l:word =~# '^`if') - (l:word ==# '`endif')
    let l:import = l:import || l:word =~# '^[it]'
    if l:import && !l:open && !l:off
      let [l:end, l:import] = [s:place(a:before, a:header.uri, extend(l:reader, {'pos': l:pos})), 0]
    endif
  endwhile
  return l:end
endfunction

function! s:fixed_note(rows, ranges) abort
  let l:out = []
  for l:why in [1, 2, 3]
    let l:fixed = filter(copy(a:rows), 'has_key(v:val, "ends") && a:ranges(v:val).fixed == l:why')
    if !empty(l:fixed)
      call add(l:out, cavim#group#fixed_reason(l:why) . ': ' . join(map(l:fixed, 'v:val.field'), ', '))
    endif
  endfor
  return l:out
endfunction

" The port a new boundary gets for this wire, marked like the endpoint's.
function! s:boundary_name(end, wire) abort
  return get(a:end, 'before', '') . a:wire . get(a:end, 'after', '')
endfunction

" Interface ports: 'connected' when one interface instance joins both ends with
" different modports.  Nothing is written for them. '' without one.
function! s:interfaces(ports) abort
  if empty(filter(copy(a:ports), 'v:val.direction ==# "interface"'))
    return ''
  elseif len(a:ports) == 1
    return 'interface port, not checked'
  endif
  let [l:p, l:q] = a:ports
  if l:p.direction !=# l:q.direction
    return 'interface port against a plain port'
  elseif matchstr(l:p.type, '^[^.]*') !=# matchstr(l:q.type, '^[^.]*')
    return 'interface conflict: ' . l:p.type . '/' . l:q.type
  endif
  " bus and bus.master name the same instance.
  let [l:a, l:b] = map(copy(a:ports), {_, v -> substitute(get(get(v, 'actual', {}), 'expr', ''), '\V.' . matchstr(v.type, '[^.]*$') . '\$', '', '')})
  if empty(l:a) || l:a !=# l:b
    return 'interface port, not checked' . (empty(l:a) || empty(l:b) ? '' : printf(': connected to %s/%s', l:a, l:b))
  endif
  return l:p.type ==# l:q.type && l:p.type =~# '\.' ? printf('interface %s: both ends are %s', l:a, l:p.type) : 'connected'
endfunction

" [7:0][3:0] behind logic or reg: more than one packed dimension.
function! s:packed(port) abort
  let l:dims = matchstr(a:port.type, '^\%(logic\|reg\)\%(\s\+signed\)\=\s*\zs\%(\[\d\+:\d\+\]\)\+$')
  return l:dims =~# '\]\[' ? l:dims : ''
endfunction

function! s:verilog(port, files) abort
  let l:v = filter(copy(a:files), 'v:val =~? "\\.v$"')
  return (empty(s:packed(a:port)) && !has_key(a:port, 'as')) || empty(l:v) ? '' : printf('%s cannot be written in Verilog (%s)', a:port.type, fnamemodify(l:v[0], ':t'))
endfunction

function! s:compatible(ports) abort
  let l:p = a:ports[0]
  let l:q = get(a:ports, 1, {})
  let l:interface = s:interfaces(a:ports)
  if !empty(l:interface)
    return l:interface
  endif
  if len(a:ports) == 1
    if index(['input', 'output'], l:p.direction) < 0
      return 'direction conflict: ' . l:p.direction
    endif
    let l:q = l:p
    if has_key(l:p, 'local')
      return printf('type %s is not visible outside its module, move it to a package', l:p.local)
    elseif has_key(l:p, 'as') && l:p.bits && l:p.as !~# '^bit\>'
      return ''
    endif
  elseif sort([l:p.direction, l:q.direction]) !=# ['input','output']
    return 'direction conflict: ' . l:p.direction . '/' . l:q.direction
  endif
  if !l:p.bits || !l:q.bits
    return 'width unknown, the port does not elaborate to a vector: ' . (l:p.bits ? l:q.name : l:p.name)
  endif
  if l:p.bits != l:q.bits
    return printf('width conflict: %d/%d', l:p.bits, l:q.bits)
  endif
  if cavim#protocol#type(l:p) !=# cavim#protocol#type(l:q) || l:p.signed != l:q.signed || l:p.type =~# '^bit\>'
    return 'type conflict: ' . l:p.type . '/' . l:q.type
  endif
  if empty(s:packed(l:p)) && (!l:p.vector || !l:q.vector
        \ || l:p.type !~# '^\%(logic\|reg\)\%(\s\+signed\)\=\s*\%(\[\d\+:\d\+\]\)\=$')
    return 'type not supported, only logic and reg vectors: ' . l:p.type
  endif
  return ''
endfunction

" New connections that would break the instance or miss a part of it when another
" configuration is on: a second `.port()`, one of two, or a comma next to nothing.
" closed: s:no_place() of each; width: that of the wire.
function! s:other_configuration(before, insts, ends, closed, width) abort
  for l:i in range(len(a:ends))
    let l:inst = a:insts[l:i]
    let l:port = '.' . a:ends[l:i].port.name
    if get(a:ends[l:i].binding, 'kind', '') ==# 'named'
      continue
    elseif !empty(l:inst.twice)
      return split(l:inst.path, '\.')[-1] . s:twice
    elseif !empty(l:inst.unlike)
      return split(l:inst.path, '\.')[-1] . l:inst.unlike
    elseif !empty(s:other_width(a:before, l:inst, a:ends[l:i].port, a:width))
      return s:other_width(a:before, l:inst, a:ends[l:i].port, a:width)
    elseif index(l:inst.off, l:port) >= 0
      return empty(a:ends[l:i].binding) ? l:port . ' is connected in another `ifdef configuration'
            \ : l:port . ' stands in another `ifdef branch too, connect each by hand'
    elseif !empty(a:ends[l:i].binding)
      continue
    elseif get(l:inst, 'conditional', 0)
      return split(l:inst.path, '\.')[-1] . s:conditional
    elseif !empty(a:closed[l:i])
      return split(l:inst.path, '\.')[-1] . a:closed[l:i]
    endif
  endfor
  return ''
endfunction

function! s:check(row, insts, closed, data, before, source) abort
  let l:problem = s:compatible(map(copy(a:row.ends), 'v:val.port'))
  if empty(l:problem)
    let l:problem = s:verilog(a:row.ends[0].port, [expand('%')])
  endif
  if empty(l:problem)
    " (The width of the wire does not matter where the instance that drives it is not there.)
    let l:if = flattennew(map(filter(range(len(a:insts)), 'a:row.ends[v:val].port.direction ==# "output"'), 'a:insts[v:val].if'))
    let l:insts = copy(a:insts)
    for l:i in empty(l:if) ? [] : filter(range(len(l:insts)), '!empty(l:insts[v:val].shaky)')
      let l:shaky = map(copy(l:insts[l:i].shaky), {_, names -> filter(copy(names), {_, n -> s:is_shaky(a:before, a:data.header, n, l:insts[l:i].if + l:if)})})
      let l:insts[l:i] = extend({'shaky': filter(l:shaky, '!empty(v:val)')}, l:insts[l:i], 'keep')
    endfor
    let l:problem = s:other_configuration(a:before, l:insts, a:row.ends, a:closed, a:row.width)
  endif
  if !empty(l:problem)
    return l:problem
  endif
  let l:used = []
  for l:e in a:row.ends
    if get(l:e.binding, 'kind', '') ==# 'named'
      call add(l:used, get(get(l:e.port, 'actual', {}), 'expr', '?'))
    endif
  endfor
  if !empty(l:used)
    return l:used ==# [a:row.wire, a:row.wire] ? 'connected' : 'existing connection: ' . join(l:used, ', ')
  endif
  " Never adopt an existing net: it may already have another driver.
  if index(a:data.symbols, a:row.wire) >= 0 || stridx(a:source, a:row.wire) >= 0 && a:source =~# '\V\<' . a:row.wire . '\>'
    return 'name in use / possible driver'
  endif
  let l:problem = s:not_always(map(copy(a:insts), '[[a:before, v:val]]'), a:row.ends, 1)
  return empty(l:problem) ? s:late(a:before, a:data, a:row.width) : l:problem
endfunction

function! s:plan(data, names, groups, prefix, before) abort
  let l:inst = copy(a:data.instances)
  if split(l:inst[0].path, '\.')[-1] !=# a:names[0]
    call reverse(l:inst)
  endif
  call map(l:inst, 's:with_branches(a:before, a:data, v:val)')
  let [l:left, l:right] = s:same_case([s:fields(l:inst[0], a:groups[0], a:data), s:fields(l:inst[1], a:groups[1], a:data)])
  let l:source = join(a:before, "\n")
  let l:closed = map(copy(l:inst), 's:no_place(a:before, v:val.open, "connection")')
  let l:rows = []
  for l:k in uniq(sort(keys(l:left) + keys(l:right)))
    let l:row = {'field': l:k, 'wire': a:prefix . '_' . l:k, 'selected': 0}
    if !has_key(l:left, l:k) || !has_key(l:right, l:k)
      let l:row.status = 'unmatched'
      let l:row.label = has_key(l:left, l:k) ? l:inst[0].path . '.' . l:left[l:k].port.name
            \ : l:inst[1].path . '.' . l:right[l:k].port.name
    else
      let l:row.ends = [l:left[l:k], l:right[l:k]]
      let [l:p, l:q] = map(copy(l:row.ends), 'v:val.port')
      let l:arrow = l:p.direction ==# 'output' ? '->' : '<-'
      let l:row.width = s:range(l:row.ends, [0, 0], 0, min(map(copy(l:inst), 'v:val.open.line')))
      let l:row.label = printf('%s.%s %s %s %s %s.%s (%s%s)', l:inst[0].path, l:p.name,
            \ l:arrow, l:row.wire, l:arrow, l:inst[1].path, l:q.name, l:p.type,
            \ l:row.width.text ==# l:p.range ? '' : ' ' . l:row.width.text)
      let l:row.status = s:check(l:row, l:inst, l:closed, a:data, a:before, l:source)
      let l:row.selected = l:row.status !~# '^\%(connected$\|interface \)'
    endif
    call add(l:rows, l:row)
  endfor
  return [l:inst, l:rows, [l:left, l:right]]
endfunction

" The module is wired once for all its instances: every field has to fit in
" each of them, and the new wire's width has to be right in each.
function! s:every_instance(data, names, groups, prefix, before, rows, check) abort
  let l:byfield = {}
  for l:r in a:rows
    let l:byfield[l:r.field] = l:r
  endfor
  for l:v in get(a:data, 'variants', [])
    let [l:inst, l:rows, l:maps] = s:plan(extend(copy(a:data), l:v), a:names, a:groups, a:prefix, a:before)
    let l:where = join(split(l:inst[0].path, '\.')[:-2], '.')
    let l:other = cavim#protocol#check(map(copy(l:inst), '[{"child": v:val}]'), a:groups, l:maps, '')
    for l:r in l:rows
      let l:main = get(l:byfield, l:r.field, {})
      if empty(l:main) || !has_key(l:main, 'ends') || !empty(l:main.status)
        continue
      endif
      let l:issues = get(l:other.errors, tolower(l:r.field), [])
      if !empty(l:r.status) || !empty(l:issues)
        let l:main.status = join(filter([l:r.status] + l:issues, '!empty(v:val)'), ', ') . ' in ' . l:where
      elseif l:r.width.text !=# l:main.width.text
        let l:main.status = printf('width differs between instances: %s, %s in %s', empty(l:main.width.text) ? '1 bit' : l:main.width.text,
              \ empty(l:r.width.text) ? '1 bit' : l:r.width.text, l:where)
      endif
    endfor
    if has_key(l:other.errors, '') && !has_key(a:check.errors, '')
      let a:check.errors[''] = map(l:other.errors[''], 'v:val . " in " . l:where')
    endif
  endfor
endfunction

function! s:choose(rows, title, check, ...) abort
  for l:r in a:rows
    let l:issues = get(a:check.errors, tolower(l:r.field), [])
    if !empty(l:issues)
      let l:r.status = join(filter([l:r.status] + l:issues, '!empty(v:val)'), ', ')
    endif
  endfor
  let l:fold = 0
  let l:page = 0
  let l:refused = 0
  while 1
    let l:selected = filter(copy(a:rows), 'v:val.selected')
    let l:blocked = filter(copy(l:selected), '!empty(v:val.status)')
    let l:details = a:0 ? s:summary(a:1, l:selected) : []
    let l:body = a:0 ? [remove(l:details, 0)] : []
    for l:r in a:rows
      if !l:fold || (l:r.selected && (!empty(l:r.status) || len(l:selected) < len(a:rows)))
        call add(l:body, (l:r.selected ? '[x] ' : '[ ] ') . l:r.label
              \ . (empty(l:r.status) ? '' : '  [' . l:r.status . ']'))
      endif
    endfor
    let l:body += l:details
    let l:n = max([1, min([13, &lines / 2 - 5])])
    let l:pages = max([1, (len(l:body) + l:n - 1) / l:n])
    let l:page = l:page % l:pages
    let l:lines = [a:title, printf('%d/%d selected, %d conflicts  %s  page %d/%d',
          \ len(l:selected), len(a:rows), len(l:blocked), l:fold ? 'folded' : 'all', l:page+1, l:pages)]
    if l:refused && !empty(l:blocked)
      let l:lines += [printf('Not applied: %d selected field%s. Leave %s out: [m] Members, Select safe fields, Done.', len(l:blocked),
            \ len(l:blocked) == 1 ? ' has a conflict' : 's have conflicts', len(l:blocked) == 1 ? 'it' : 'them')]
    endif
    " What is to be done first stands behind the label, where the window can cut it off.
    let l:lines += uniq(sort(map(filter(copy(a:rows), 'v:val.status =~# " first$\\| by hand$" && strdisplaywidth(v:val.label . v:val.status) + 8 >= &columns'),
          \ 'v:val.status')))
    let l:lines += a:check.header + get(a:check.errors, '', []) + a:check.warnings
    let l:command = split(a:title)[0]
    call cavim#ui#preview(l:command, l:lines + l:body[l:page*l:n : (l:page+1)*l:n-1])
    let l:c = cavim#ui#confirm_choice(l:command . '?', "&Apply\n&Members\n&Fold\n&Page", 0)
    if l:c == 2
      let l:members = filter(copy(a:rows), 'has_key(v:val, "ends") && v:val.status !=# "connected"')
      while 1
        let l:menu = ['Done', 'Select safe fields', 'Clear selection']
              \ + map(copy(l:members), '(v:val.selected ? "[x] " : "[ ] ") . v:val.field . " " . v:val.status')
        let l:pick = cavim#ui#select(l:menu, 'Toggle fields, then Done')
        if l:pick < 0
          return []
        elseif !l:pick
          break
        elseif l:pick <= 2
          for l:r in a:rows
            let l:r.selected = l:pick == 1 && empty(l:r.status)
          endfor
        else
          let l:members[l:pick-3].selected = !l:members[l:pick-3].selected
        endif
      endwhile
      let l:page = 0
    elseif l:c == 3
      let l:fold = !l:fold
      let l:page = 0
    elseif l:c == 4
      let l:page += 1
    elseif l:c == 1
      if !empty(l:blocked)
        let l:refused = 1
        continue
      endif
      return !empty(l:selected) && cavim#protocol#approve(a:check) ? l:selected : []
    elseif l:refused && !empty(l:blocked)
      throw 'Group: selected conflicts, nothing changed. Members in the preview selects the safe fields'
    else
      return []
    endif
  endwhile
endfunction

" The indent of what a module contains: that of the instance (some start at the
" first column).
function! s:item_indent(before, instance) abort
  return matchstr(get(a:before, a:instance.open.line - 1, ''), '^\s*')
endfunction

" Build one WorkspaceEdit for the whole group. Anchors must be literal
" parentheses / semicolons in this buffer, including for explicit .port().
function! s:render(before, header, inst, selected, uri) abort
  let l:decls = []
  let l:missing = [[], []]
  let l:edits = []
  let l:styles = map(copy(a:inst), 's:style(a:before, v:val)')
  for l:r in a:selected
    call add(l:decls, [s:item_indent(a:before, a:inst[0]) . 'wire ' . (l:r.ends[0].port.signed ? 'signed ' : '')
          \ . (empty(l:r.width.text) ? '' : l:r.width.text . ' ') . l:r.wire . ';', l:r.if])
    for l:i in [0, 1]
      let l:e = l:r.ends[l:i]
      if empty(l:e.binding)
        call add(l:missing[l:i], [l:e.port.name, l:r.wire, l:r.if])
      else
        call add(l:edits, s:fill(a:before, l:e.binding.open, l:r.wire, l:styles[l:i]))
      endif
    endfor
  endfor
  call s:insert_bindings(a:before, a:inst, l:missing, l:edits)
  call add(l:edits, s:declare(a:before, a:header, map(copy(a:selected), 'v:val.width.after'), a:inst, s:lines(l:decls)))
  return {'changes': {a:uri : s:text_edits(a:before, a:uri, l:edits)}}
endfunction

" New connections go behind the last one, as a person writes them, else (`ifdef or
" a macro in the list, a conditional one, a last one that synthesis leaves out) in
" front of the first.  That is behind the `endif when the list opens in a branch.
function! s:insert_bindings(before, inst, missing, edits) abort
  for l:i in range(len(a:inst))
    if empty(a:missing[l:i])
      continue
    endif
    let l:at = a:inst[l:i].open
    let l:line = a:before[l:at.line-1]
    let l:base = matchstr(l:line, '^\s*')
    let l:style = s:style(a:before, a:inst[l:i])
    let l:more = !empty(a:inst[l:i].bindings)
    let l:items = map(copy(a:missing[l:i]), '[cavim#inst#binding(v:val[0], v:val[1], l:style), v:val[2]]')
    let l:last = !l:more || !empty(filter(copy(l:items), '!empty(v:val[1])')) ? {} : s:last_port(a:before, l:at, 1)
    if empty(l:last)
      let l:at = s:list_start(a:before, l:at)
      let l:line = a:before[l:at.line-1]
      call map(l:items, '[l:style.indent . v:val[0], v:val[1]]')
      call add(a:edits, [l:at, l:at.token, "\n" . join(s:list_lines(l:items, l:more), "\n")
            \ . (s:rest_blank(strpart(l:line, l:at.col)) ? '' : "\n" . (l:more ? l:style.indent : l:base))])
      continue
    endif
    let l:between = ",\n" . l:style.indent
    let l:body = join(map(copy(l:items), 'l:between . v:val[0]'), '')
    if l:last.line == l:at.line && strdisplaywidth(l:line . substitute(l:body, '\n\s*', ' ', 'g')) <= 100
      " A list on one line stays there while it fits.
      let l:body = substitute(l:body, '\n\s*', ' ', 'g')
    endif
    let l:token = a:before[l:last.line-1][l:last.col-1]
    if l:last.line != l:at.line && s:rest_blank(strpart(a:before[l:last.line-1], l:last.col))
      " The comma in front of a comment that belongs to the line.
      call extend(a:edits, [[l:last, l:token, ','], [l:last, l:token, l:body[1:]]])
    else
      call add(a:edits, [l:last, l:token, l:body])
    endif
  endfor
endfunction

" The style of the connections of an instance in before.
function! s:style(before, inst) abort
  let l:line = a:before[a:inst.open.line-1]
  let l:last = a:inst.open.line
  while l:last < len(a:before) && a:before[l:last-1] !~# ')\s*;'
    let l:last += 1
  endwhile
  return cavim#inst#binding_style([strpart(l:line, a:inst.open.col - 1)] + a:before[a:inst.open.line : l:last-1],
        \ matchstr(l:line, '^\s*') . '    ')
endfunction

" The edit that puts net into the empty `()` whose `(` is at open.
function! s:fill(before, open, net, style) abort
  let l:there = matchstr(a:before[a:open.line-1], '^\s*\ze)', a:open.col)
  let l:style = a:style.blanks < 0 && !empty(l:there) ? extend({'blanks': 1}, a:style, 'keep') : a:style
  let l:text = cavim#inst#binding_net(a:net, l:style)
  return [a:open, '(' . l:there, '(' . l:text . repeat(' ', strlen(l:there) - strlen(l:text)), 2]
endfunction

" Nothing but a comment follows on the line: it belongs to what is before it,
" and new lines go after it.  A translate_off belongs to what follows.
function! s:rest_blank(rest) abort
  return !cavim#inst#switches(a:rest) && a:rest =~# '^\s*\%(/\*\%(\%(\*/\)\@!.\)*\*/\s*\)*\%(//.*\)\=$'
endfunction

" Items [text, conditions] of the group as lines, those inside the same `ifdef
" together, after the unconditional ones.
function! s:lines(items) abort
  let l:out = []
  let l:groups = []
  for [l:text, l:if] in a:items
    if empty(l:if)
      call add(l:out, l:text)
      continue
    endif
    let l:at = index(map(copy(l:groups), 'v:val[0]'), l:if)
    if l:at < 0
      call add(l:groups, [l:if, []])
    endif
    call add(l:groups[l:at][1], l:text)
  endfor
  for [l:if, l:texts] in l:groups
    let l:out += l:if + l:texts + repeat(['`endif'], len(l:if))
  endfor
  return l:out
endfunction

" The same at the start of a list.  `more`: something that is there in every
" configuration follows.  A conditional item has its comma inside the `ifdef,
" so it needs one behind it that is always there.
function! s:list_lines(items, more) abort
  let l:always = filter(copy(a:items), 'empty(v:val[1])')
  let l:some = filter(copy(a:items), '!empty(v:val[1])')
  if empty(l:always) && !a:more
    if len(uniq(sort(map(copy(l:some), 'string(v:val[1])')))) > 1
      throw 'Group: nothing in this list is outside `ifdef, connect a field that is always there too'
    endif
    let l:last = remove(l:some, -1)
    return s:lines(map(l:some, '[v:val[0] . ",", v:val[1]]') + [l:last])
  endif
  let l:always = map(l:always, 'v:val[0]')
  return s:lines(map(l:some, '[v:val[0] . ",", v:val[1]]'))
        \ + map(copy(l:always), 'v:val . (v:key < len(l:always) - 1 || a:more ? "," : "")')
endfunction

" row.if: the `ifdef and `ifndef lines that have to stand around everything
" that is written for this field, since a port or net it follows is only there
" inside them.  legs: per end the steps down to its instance, each with uri,
" module and instance name, the instance (inst), and the conditions around the
" module (around).
" row.around: those around the connection, or around the whole instance or module; the
" ones of its port do not make a `.p()` outside of them right.
function! s:conditions(legs, rows, export) abort
  let l:rows = filter(copy(a:rows), 'has_key(v:val, "ends")')
  let l:all = []
  for l:i in range(len(empty(l:rows) ? [] : a:legs))
    let l:s = a:legs[l:i][-1]
    let l:r = s:ask_conditions(l:s, map(copy(l:rows), 'v:val.ends[l:i].port.name'),
          \ map(filter(copy(l:rows), 'has_key(v:val, "tap")'), 'v:val.tap') + [l:s.name], [])
    for l:row in l:rows
      let l:e = l:row.ends[l:i]
      let l:port = get(l:r.ports, l:e.port.name, [])
      let l:tapped = get(l:e.binding, 'kind', '') ==# 'named' && has_key(l:row, 'tap')
      let l:same = l:tapped && get(l:s.inst.same, l:e.port.name, v:null) is l:row.tap
      let l:here = get(l:r.connected, l:e.port.name, []) + (l:same ? [] : get(l:s.inst.head, l:e.port.name, []))
      let l:if = l:port + (a:export || l:tapped && !l:same ? l:here : [])
      if get(l:e.binding, 'kind', '') ==# 'named'
        let l:if += get(l:r.declared, get(l:row, 'tap', ''), [])
      endif
      let l:row.if = get(l:row, 'if', []) + filter(l:if, 'index(get(l:row, "if", []), v:val) < 0')
      let l:around = get(l:r.declared, l:s.name, []) + l:s.around
      let l:row.around = get(l:row, 'around', []) + [l:here + l:around]
      let l:row.only = get(l:row, 'only', []) + [filter(copy(l:here), 'index(l:around, v:val) < 0')]
      let l:row.always = get(l:row, 'always', []) + [empty(l:port)]
    endfor
  endfor
  for l:row in l:rows
    let l:row.if = filter(copy(l:row.if), 'index(l:row.if, v:val) == v:key')
    for l:i in range(len(empty(l:row.status) ? l:row.ends : []))
      " An empty `.p()` that is not there in every configuration of the field.
      let l:only = filter(copy(l:row.only[l:i]), 'index(l:row.if, v:val) < 0')
      if empty(l:row.status) && !empty(l:only) && !empty(l:row.ends[l:i].binding) && l:row.ends[l:i].binding.kind !=# 'named'
        let l:row.status = printf('%s.%s() stands only inside %s, delete it first', a:legs[l:i][-1].name, l:row.ends[l:i].port.name, join(l:only))
      endif
    endfor
    let l:all += filter(copy(l:row.if), 'index(l:all, v:val) < 0')
  endfor
  if empty(l:all)
    return []
  endif
  let l:off = {}
  for l:s in flattennew(a:legs)
    let l:key = l:s.module
    if !has_key(l:off, l:key)
      let l:holds = s:ask_conditions(l:s, [], [], l:all).holds
      let l:off[l:key] = filter(copy(l:all), '!l:holds[v:key]')
    endif
  endfor
  let l:notes = []
  for l:row in filter(copy(l:rows), '!empty(v:val.if)')
    let l:row.label .= '  inside ' . join(l:row.if)
    if !empty(l:row.status)
      continue
    endif
    for l:c in l:row.if
      if index(l:row.if, substitute(l:c, '^`if\(n\=\)def', '\=submatch(1) ==# "n" ? "`ifdef" : "`ifndef"', '')) >= 0
        let l:row.status = 'the two ends are never there together: ' . join(l:row.if)
      endif
      for l:m in sort(keys(l:off))
        if empty(l:row.status) && index(l:off[l:m], l:c) >= 0
          let l:row.status = printf('exists only inside %s, which does not hold in the file of %s', l:c, l:m)
        endif
      endfor
    endfor
    for l:i in range(len(l:row.ends))
      let l:e = l:row.ends[l:i]
      if empty(l:row.status) && index(['open', 'placeholder', 'same'], get(l:e.binding, 'kind', '')) >= 0
            \ && !empty(filter(copy(l:row.if), 'index(l:row.around[l:i], v:val) < 0'))
        let l:row.status = printf('%s.%s() stands outside %s, delete it first', a:legs[l:i][-1].name, l:e.port.name, join(l:row.if))
      elseif len(l:row.ends) > 1 && l:e.port.direction ==# 'input' && l:row.always[l:i]
        call add(l:notes, l:e.port.name . ' is driven only inside ' . join(l:row.if))
      endif
    endfor
  endfor
  return l:notes
endfunction

function! s:ask_conditions(step, ports, nets, conditions) abort
  let l:r = cavim#lsp#execute('lazyverilog.connectConditions', [a:step.uri, a:step.module, a:step.name,
        \ join(a:ports, "\n"), join(a:nets, "\n"), join(a:conditions, "\n")])
  let l:r = get(l:r, 'result', 0)
  if type(l:r) != v:t_dict || has_key(l:r, 'error')
    throw 'Group: ' . (type(l:r) == v:t_dict ? l:r.error : 'requires a server with connectConditions')
  endif
  return l:r
endfunction

" edits: [place of the token, token, text, 1: in front of the token, 2: for it].
function! s:text_edits(before, uri, edits) abort
  let l:out = []
  for l:edit in a:edits
    let [l:at, l:token, l:text] = l:edit[:2]
    let l:line = get(a:before, l:at.line-1, '')
    if l:at.uri !=# a:uri || strpart(l:line, l:at.col-1, strlen(l:token)) !=# l:token
      throw 'Group: unsafe source location, nothing changed'
    endif
    let l:col = l:at.col - 1 + (get(l:edit, 3, 0) == 1 ? 0 : strlen(l:token))
    if l:text[0] ==# "\n" && !get(l:edit, 3, 0) && s:rest_blank(strpart(l:line, l:col))
      let l:col = strlen(l:line)
    endif
    let l:pos = {'line': l:at.line-1, 'character': cavim#lsp#byte_to_col(l:line, l:col)}
    let l:end = get(l:edit, 3, 0) == 2 ? extend({'character': cavim#lsp#byte_to_col(l:line, l:at.col - 1)}, l:pos, 'keep') : l:pos
    call add(l:out, {'range': {'start': l:end, 'end': l:pos}, 'newText': l:text})
  endfor
  return l:out
endfunction

function! cavim#group#command(args) abort
  let l:args = split(a:args)
  let l:parts = map(copy(l:args[:1]), 'split(v:val, "\\.", 1)')
  if len(l:args) == 3 && (len(l:parts[0]) > 2 || len(l:parts[1]) > 2)
    return cavim#group#route(a:args, 0)
  endif
  if len(l:args) != 3 || len(l:parts[0]) != 2 || len(l:parts[1]) != 2
        \ || !empty(filter(l:parts[0] + l:parts[1] + [l:args[2]], 'v:val !~# s:id'))
        \ || l:parts[0][0] ==# l:parts[1][0]
    call cavim#ui#error('Usage: :CvConnectGroup U_ISP.out U_DMA.in isp')
    return 0
  endif
  let l:names = [l:parts[0][0], l:parts[1][0]]
  let l:groups = [l:parts[0][1], l:parts[1][1]]
  let l:buf = bufnr('%')
  let l:win = win_getid()
  let l:before = getline(1, '$')
  let l:query = [cavim#lsp#buffer_uri(), cavim#instpath#cursor_module()] + l:names + ['=']
  try
    if empty(l:query[1]) || !&modifiable || &readonly
      throw 'Group: place cursor inside a writable parent module'
    endif
    let l:data = s:query(l:query)
    let [l:inst, l:rows, l:maps] = s:plan(l:data, l:names, l:groups, l:args[2], l:before)
    if empty(l:rows)
      throw 'Group: no matching fields' . s:groups_there(l:inst, l:groups)
    endif
    let l:legs = map(copy(l:inst), '[{"child": v:val}]')
    let l:check = cavim#protocol#check(l:legs, l:groups, l:maps, '')
    call s:every_instance(l:data, l:names, l:groups, l:args[2], l:before, l:rows, l:check)
    let l:around = s:around_module(l:before, l:data.header)
    let l:check.warnings += s:conditions(map(copy(l:inst), '[{"uri": l:query[0], "module": l:query[1], "name": split(v:val.path, "\\.")[-1], "inst": v:val, "around": l:around}]'), l:rows, 0)
    let l:check.warnings += l:data.notes + s:fixed_note(l:rows, {r -> r.width})
    try
      let l:selected = s:choose(l:rows, 'ConnectGroup ' . a:args . '  ' . expand('%:t'), l:check)
    finally
      call cavim#ui#close_preview()
      call win_gotoid(l:win)
    endtry
    if empty(l:selected)
      call cavim#ui#echo('ConnectGroup: nothing changed', 'None')
      return 0
    endif
    if cavim#config().clock_domains !=# l:check.domains || bufnr('%') != l:buf || s:query(l:query) !=# l:data || getline(1, '$') !=# l:before
          \ || !&modifiable || &readonly
      throw 'Group: design changed after preview, nothing applied'
    endif
    let l:edit = s:render(l:before, l:data.header, l:inst, l:selected, l:query[0])
    if cavim#lsp#apply_workspace_edit(l:edit) <= 0
      throw 'Group: buffer update failed'
    endif
    call cavim#connect#remember_group(a:args, l:before)
    call cavim#ui#echo('ConnectGroup: connected ' . len(l:selected) . ' fields (:CvUndo)', 'None')
    return 1
  catch /^Group:/
    call cavim#ui#warn('Connect' . v:exception)
    return 0
  endtry
endfunction

" Completion of `instance.group`: the instances of the module under the cursor,
" after the dot the prefixes its port names have in common.  An export takes a
" single port too: those in no group, or all that match when no group does.
function! cavim#group#complete(lead, line, pos) abort
  let l:dot = strridx(a:lead, '.')
  let l:root = cavim#instpath#cursor_module()
  if empty(l:root)
    return []
  elseif l:dot < 0
    return map(filter(cavim#group#child_names(cavim#lsp#buffer_uri(), l:root), 'stridx(v:val, a:lead) == 0'), 'v:val . "."')
  endif
  let l:inst = strpart(a:lead, 0, l:dot)
  let l:names = []
  try
    if l:inst !~# '\.'
      let l:data = s:query([cavim#lsp#buffer_uri(), l:root, l:inst, '', '*'])
      let l:names = map(copy(l:data.instances[0].ports), 'v:val.name')
    endif
  catch /^Group:/
  endtry
  let l:groups = s:prefixes(l:names)
  let l:typed = strpart(a:lead, l:dot + 1)
  let l:found = filter(copy(l:groups), 'stridx(v:val, l:typed) == 0')
  if a:line =~? '^[^.]*export'
    let l:found += filter(sort(copy(l:names)), {_, name -> stridx(name, l:typed) == 0
          \ && (empty(l:found) || empty(filter(copy(l:groups), 'stridx(name, v:val . "_") == 0')))})
  endif
  return map(l:found, 'l:inst . "." . v:val')
endfunction

" What two or more names start with, up to an underscore: out of out_data and
" out_valid.
function! s:prefixes(names) abort
  let l:count = {}
  for l:name in a:names
    let l:end = stridx(l:name, '_', 1)
    while l:end > 0
      let l:prefix = strpart(l:name, 0, l:end)
      let l:count[l:prefix] = get(l:count, l:prefix, 0) + 1
      let l:end = stridx(l:name, '_', l:end + 1)
    endwhile
  endfor
  return sort(keys(filter(l:count, 'v:val > 1')))
endfunction

" For a group no port belongs to: what was asked for, and the groups there are.
function! s:groups_there(instances, groups) abort
  let l:out = ''
  for l:i in range(len(a:instances))
    let l:names = map(copy(a:instances[l:i].ports), 'v:val.name')
    let l:there = s:prefixes(l:names)
    let l:out .= printf("\n%s has no ports %s_*%s; %s", a:instances[l:i].path, a:groups[l:i],
          \ index(l:names, a:groups[l:i]) >= 0 ? ' (' . a:groups[l:i] . ' is one port, name what comes before a "_")' : '',
          \ empty(l:there) ? 'its port names have no common start' : 'its groups: ' . join(l:there, ', '))
  endfor
  return l:out
endfunction

" The same for an export, which takes one port as well, in one line.
function! s:no_port(instance, name) abort
  let l:there = s:prefixes(map(copy(a:instance.ports), 'v:val.name'))
  let l:out = printf('Group: no port %s, %s has no ports %s_*', a:name, a:instance.path, a:name)
  let l:list = l:there[:5]
  while len(l:list) > 1 && strlen(l:out . join(l:list, ', ')) > 97
    call remove(l:list, -1)
  endwhile
  return l:out . (empty(l:there) ? '' : '; its groups: ' . join(l:list, ', ') . (len(l:list) < len(l:there) ? ', ...' : ''))
endfunction

" The instances in module, in the order of the text.
function! cavim#group#child_names(uri, module) abort
  let l:reply = cavim#lsp#rpc('textDocument/documentSymbol',
        \ {'textDocument': {'uri': a:uri}}, {'handleError': 0})
  let l:names = []
  for l:s in type(get(l:reply, 'result', 0)) == v:t_list ? l:reply.result : []
    if l:s.name ==# a:module
      call s:collect(l:s, l:names)
    endif
  endfor
  return l:names
endfunction

function! s:collect(symbol, names) abort
  for l:c in get(a:symbol, 'children', [])
    if l:c.kind == 19
      call add(a:names, l:c.name)
    else
      call s:collect(l:c, a:names)
    endif
  endfor
endfunction

" C5 paths are relative to the module under the cursor. Each step is a
" parent definition plus the particular child whose binding will change.
function! s:step(uri, module, name, parent, inspect) abort
  let l:data = s:query([a:uri, a:module, a:name, '']
        \ + (a:inspect ? [empty(a:parent) ? '*' : a:parent] : []))
  let l:child = l:data.instances[0]
  if !has_key(l:data, 'portList')
    throw 'Group: requires C5 server'
  endif
  if (empty(a:parent) && l:data.header.uri !=# a:uri)
        \ || (!empty(a:parent) && !a:inspect && l:child.path !=# a:parent . '.' . a:name)
        \ || l:child.open.uri !=# l:data.header.uri
    throw 'Group: route does not match ' . a:module . '.' . a:name
  endif
  for l:b in l:child.bindings
    " `.*` can be read, only not edited.
    if empty(l:b.name) && !(a:inspect && l:b.kind ==# 'wildcard')
      throw 'Group: positional or wildcard connection at ' . l:child.path
    endif
  endfor
  return {'data': l:data, 'child': l:child, 'module': a:module,
        \ 'file': cavim#lsp#fname_from_uri(l:data.header.uri)}
endfunction

function! s:route_plan(uri, root, paths, export, inspect) abort
  let l:paths = deepcopy(a:paths)
  let l:module = a:root
  let l:parent = ''
  " Descend to the common parent without adding ports above it.
  while !a:export && l:paths[0][0] ==# l:paths[1][0]
    if min(map(copy(l:paths), 'len(v:val)')) == 1
      throw 'Group: endpoints must be on distinct branches'
    endif
    let l:step = s:step(a:uri, l:module, remove(l:paths[0], 0), l:parent, a:inspect)
    call remove(l:paths[1], 0)
    let l:module = l:step.child.module
    let l:parent = l:step.child.path
  endwhile
  let l:plan = {'legs': [], 'files': {}, 'export': a:export, 'ports': 0, 'instances': 0}
  for l:path in l:paths
    let l:leg = []
    let l:mod = l:module
    let l:base = l:parent
    for l:name in l:path
      if !a:inspect && !empty(l:leg) && get(l:leg[-1].child, 'conditional', 0)
        throw 'Group: ' . l:leg[-1].child.path . s:conditional
      elseif !a:inspect && !empty(l:leg) && !empty(l:leg[-1].closed)
        throw 'Group: ' . l:leg[-1].child.path . l:leg[-1].closed
      elseif !a:inspect && !empty(l:leg) && !empty(l:leg[-1].child.unlike)
        throw 'Group: ' . l:leg[-1].child.path . l:leg[-1].child.unlike
      endif
      let l:s = s:step(a:uri, l:mod, l:name, l:base, a:inspect)
      let l:s.boundary = a:export || !empty(l:leg)
      if !a:inspect && l:s.boundary
        for l:site in get(l:s.data, 'sites', [])
          if get(l:site, 'ordered', 0)
            throw printf('Group: write .port(signal) first: %s is connected by position at %s:%d, new ports would shift its connections',
                  \ l:mod, fnamemodify(cavim#lsp#fname_from_uri(l:site.uri), ':~:.'), l:site.line)
          endif
        endfor
      endif
      if !a:inspect && l:s.boundary && type(l:s.data.portList) == v:t_string
        throw 'Group: ' . l:mod . ' has ' . l:s.data.portList
      endif
      let l:plan.ports += l:s.boundary
      let l:plan.instances += 1
      let l:f = l:s.file
      if !a:inspect && !has_key(l:plan.files, l:f)
        if !filereadable(l:f)
          throw 'Group: missing file ' . l:f
        endif
        let l:bnr = cavim#lsp#file_bufnr(l:f)
        let l:disk = cavim#lsp#file_lines(l:f)
        let l:loaded = l:bnr > 0 && bufloaded(l:bnr)
        if !filewritable(l:f) || (l:loaded && (!getbufvar(l:bnr, '&modifiable') || getbufvar(l:bnr, '&readonly')))
          throw 'Group: read-only file ' . l:f
        endif
        let l:plan.files[l:f] = {'disk': l:disk, 'before': l:loaded ? getbufline(l:bnr, 1, '$') : l:disk,
              \ 'uri': l:s.data.header.uri}
      endif
      if !a:inspect
        let l:before = l:plan.files[l:f].before
        let l:s.child = s:with_branches(l:before, l:s.data, l:s.child)
        let l:s.around = s:around_module(l:before, l:s.data.header)
        let l:s.closed = empty(l:s.child.twice) ? s:no_place(l:before, l:s.child.open, 'connection') : s:twice
        let l:several = l:s.boundary && s:common(l:before, l:s.data.header, l:s.child.open.line, s:words).closes
        let l:why = !l:s.boundary ? '' : l:s.data.portList is v:null
              \ ? l:several ? ' has no port list and its header stands inside `ifdef, write the list first' : ''
              \ : l:several ? ' has a complete header in each `ifdef branch, write the ports and connections by hand'
              \ : s:no_place(l:before, l:s.data.portList, 'port')
        if !empty(l:why)
          throw 'Group: ' . l:mod . l:why
        endif
      endif
      call add(l:leg, l:s)
      let l:mod = l:s.child.module
      let l:base = l:s.child.path
    endfor
    for l:n in a:inspect ? [] : range(1, len(l:leg) - 1)
      call s:hand_down(l:plan.files[l:leg[0].file].before, l:leg[l:n - 1].child, l:leg[l:n].child)
    endfor
    call add(l:plan.legs, l:leg)
  endfor
  return l:plan
endfunction

" Of an export: the ports that have their new name as the connection already,
" typed before the net exists.  Nothing declares it and nothing else in the file
" names it, so only the declaration lacks.
function! s:wired_already(step, map, prefix) abort
  let l:bnr = cavim#lsp#file_bufnr(a:step.file)
  let l:lines = l:bnr > 0 && bufloaded(l:bnr) ? getbufline(l:bnr, 1, '$') : cavim#lsp#file_lines(a:step.file)
  let l:text = join(map(copy(l:lines), 'substitute(v:val, "//.*", "", "")'), "\n")
  for [l:k, l:e] in items(a:map)
    let l:net = s:boundary_name(l:e, a:prefix . (has_key(l:e, 'whole') ? '' : '_' . l:k))
    " (.name(name): the port in front of it is not a use.)
    if get(l:e.binding, 'kind', '') ==# 'named' && get(get(l:e.port, 'actual', {}), 'expr', '') ==# l:net
          \ && len(split(l:text, '\C[.[:alnum:]_$]\@<!' . l:net . '\>', 1)) == 2
      let l:e.binding = {'kind': 'same', 'net': l:net}
      unlet l:e.port.actual
    endif
  endfor
endfunction

function! s:route_check(plan, row) abort
  let l:problem = s:compatible(map(copy(a:row.ends), 'v:val.port'))
  if empty(l:problem)
    let l:problem = s:verilog(a:row.ends[0].port, map(flattennew(copy(a:plan.legs)), 'v:val.file'))
  endif
  if !empty(l:problem)
    return l:problem
  endif
  let l:before = a:plan.files[a:plan.legs[0][0].file].before
  for l:i in range(len(a:plan.legs))
    let l:leg = a:plan.legs[l:i]
    let l:end = a:row.ends[l:i]
    let l:port = s:boundary_name(l:end, a:row.wire)
    for l:s in l:leg
      let l:name = l:s.boundary ? l:port : a:row.wire
      " The name AutoInst wrote for this very port is free.
      if index(l:s.data.symbols, l:name) >= 0
            \ && !(l:s is l:leg[-1] && get(l:end.binding, 'kind', '') ==# 'placeholder' && l:name ==# l:end.port.name)
            \ && !(l:s is l:leg[-1] && get(l:end.binding, 'net', '') ==# l:name)
        return l:s.module . ': name in use / possible driver'
      endif
    endfor
    let l:width = s:route_width(a:plan, a:row, l:i, 0)
    let l:problem = s:other_configuration(l:before, [l:leg[-1].child], [l:end], [l:leg[-1].closed], l:width)
    if !empty(l:problem)
      return l:problem
    endif
    if get(l:end.binding, 'kind', '') !=# 'named'
      continue
    endif
    let l:p = l:end.port
    let l:actual = get(l:p, 'actual', {})
    let l:old = get(l:actual, 'expr', '')
    if l:p.direction !=# 'output'
      return 'existing input: ' . l:old
    endif
    let l:drivers = get(l:leg[-1].data.drivers, l:old, -1)
    if l:old !~# s:id || get(l:actual, 'implicit', 1) || l:actual.bits != l:p.bits
          \ || l:actual.signed != l:p.signed || l:drivers != 1
      return printf('unsafe existing driver: %s (%d drivers)', l:old, l:drivers)
    endif
    if has_key(l:p, 'as') && l:actual.type !=# l:p.type
      return printf('existing driver %s has another type: %s', l:old, l:actual.type)
    endif
    " The assign is there in every configuration, or in that of the connection.
    let l:child = l:leg[-1].child
    if !empty(filter(copy(l:child.twice), 'get(v:val, l:p.name, v:null) isnot l:old'))
      return split(l:child.path, '\.')[-1] . s:twice
    elseif !a:plan.export && index(l:child.off, '.' . l:p.name) >= 0 && get(l:child.same, l:p.name, v:null) isnot l:old
      return '.' . l:p.name . ' is connected in another `ifdef configuration'
    elseif l:child.unlike =~# 'its list' || !empty(l:child.unlike) && get(l:child.same, l:p.name, l:old) is l:old
      return split(l:child.path, '\.')[-1] . l:child.unlike
    elseif get(l:child.same, l:p.name, l:old) is l:old && !empty(s:other_width(l:before, l:child, l:p, l:width))
      return s:other_width(l:before, l:child, l:p, l:width)
    endif
    let a:row.tap = l:old
    let a:row.label .= '  keep driver ' . l:old
  endfor
  let l:problem = s:not_always(map(copy(a:plan.legs), {_, leg -> map(copy(leg), '[a:plan.files[v:val.file].before, v:val.child]')}), a:row.ends, !a:plan.export)
  if empty(l:problem) && !a:plan.export
    return s:late(l:before, a:plan.legs[0][0].data, s:route_width(a:plan, a:row, 0, 0))
  endif
  return l:problem
endfunction

function! s:route_maps(plan, groups) abort
  let l:maps = []
  for l:leg in a:plan.legs
    let l:data = l:leg[-1].data
    let l:map = s:fields(l:leg[-1].child, a:groups[len(l:maps)], a:plan.export ? extend({'export': 1}, l:data) : l:data)
    for l:e in l:data.inspect ? [] : values(l:map)
      " Of the plan, which stays as the server gave it.
      let l:e.port = extend(copy(l:e.port), a:plan.export ? get(get(get(l:data, 'types', {}), l:leg[-1].child.path, {}), l:e.port.name, {}) : {})
      if has_key(l:e.binding, 'placeholder')
        " The name of the port and nothing behind it: AutoInst wrote it.
        let l:e.binding = {'kind': 'placeholder', 'place': l:e.binding.placeholder}
        silent! unlet l:e.port.actual
      endif
    endfor
    call add(l:maps, l:map)
  endfor
  return s:same_case(s:pair_whole(l:maps))
endfunction

function! s:route_rows(plan, maps, prefix) abort
  let l:maps = a:maps
  let l:keys = flattennew(map(copy(l:maps), 'keys(v:val)'))
  let l:rows = []
  for l:k in uniq(sort(l:keys))
    let l:whole = a:plan.export && has_key(l:maps[0][l:k], 'whole')
    let l:r = {'field': l:k, 'wire': a:prefix . (l:whole ? '' : '_' . l:k), 'selected': 0}
    let l:ends = []
    let l:labels = []
    for l:i in range(len(l:maps))
      if has_key(l:maps[l:i], l:k)
        let l:e = l:maps[l:i][l:k]
        call add(l:ends, l:e)
        call add(l:labels, a:plan.legs[l:i][-1].child.path . '.' . l:e.port.name)
      endif
    endfor
    let l:r.label = l:labels[0]
    if len(l:ends) != len(l:maps)
      let l:r.status = 'unmatched'
    else
      let l:r.ends = l:ends
      let l:p = l:ends[0].port
      let l:arrow = l:p.direction ==# 'output' ? ' -> ' : ' <- '
      let l:r.label .= l:arrow . (a:plan.export ? s:boundary_name(l:ends[0], l:r.wire) : l:r.wire) . (a:plan.export ? '' : l:arrow . l:labels[1]) . ' (' . l:p.type . ')'
      let l:r.status = s:route_check(a:plan, l:r)
      let l:r.selected = l:r.status !~# '^\%(connected$\|interface \)'
    endif
    call add(l:rows, l:r)
  endfor
  return l:rows
endfunction

function! s:summary(plan, selected) abort
  let l:n = len(a:selected)
  let l:out = [printf('%d files, %d ports, %d wires, %d instances, %d existing drivers',
        \ len(a:plan.files), a:plan.ports*l:n, a:plan.export ? 0 : l:n, a:plan.instances,
        \ len(filter(copy(a:selected), 'has_key(v:val, "tap")')))]
  for l:f in sort(keys(a:plan.files))
    call add(l:out, fnamemodify(l:f, ':~:.') . ' [' . cavim#connect#file_state(l:f, keys(a:plan.files)) . ']')
    for l:leg in a:plan.legs
      for l:s in l:leg
        if l:s.file ==# l:f
          call add(l:out, printf('  %s:%d %s %s', l:s.module, l:s.child.line, l:s.child.path,
                \ l:s.boundary ? 'port' : 'wire'))
        endif
      endfor
    endfor
  endfor
  return l:out
endfunction

" How the ports in the list that opens at open are declared: `logic` when that
" is the type of all that have no other name for it (`output logic` is a variable,
" which its one driver may drive), else `wire`; and the width of `input  `
" where it is filled up.
function! s:port_style(before, open) abort
  let l:text = ''
  for l:line in a:open is v:null ? [] : a:before[a:open.line-1 :]
    let l:text .= substitute(l:line, '//.*\|^\s*`.*', '', '') . ' '
    if l:text =~# ')\s*;\s*$'
      break
    endif
  endfor
  let l:kinds = {'logic': 0, 'other': 0}
  let l:width = 0
  for l:item in split(strpart(l:text, a:open is v:null ? 0 : a:open.col), ',')
    let l:m = matchlist(l:item, '\C^[^[:alnum:]_$]*\(\%(input\|output\)\s\+\)\(\%(signed\|unsigned\|var\|bit\|reg\|wire\|tri\|logic\)\>\|\[\|\h\)\(.*\)')
    if empty(l:m)
      continue
    endif
    let l:width = max([l:width, l:m[1] ==# 'output ' ? 0 : strlen(l:m[1])])
    if l:m[2] ==# 'logic'
      let l:kinds.logic += 1
    elseif strlen(l:m[2]) > 1 || l:m[2] ==# '[' || l:m[3] !~# '^[[:alnum:]_$:.]*\%(\s\+\|\s*\[[^]]*\]\s*\)\+\h'
      let l:kinds.other += 1
    endif
  endfor
  return {'kind': l:kinds.logic && !l:kinds.other ? 'logic' : 'wire', 'width': l:width}
endfunction

" With `default_nettype none an input needs its `wire`.
function! s:port_kind(before, style, direction) abort
  return a:direction ==# 'output' || a:direction ==# 'input' && match(a:before, '\C^\s*`default_nettype\s\+none\>') < 0 ? a:style.kind : 'wire'
endfunction

" The new ports of a module: behind the last one, as a person writes them, else
" (`ifdef in the list, a conditional port, a last one that synthesis leaves out, a
" second leg here) as the first ones.
function! s:boundary_edits(step, before, declarations, first) abort
  let l:d = a:step.data
  let l:last = a:first || l:d.portList is v:null || !l:d.hasPorts || !empty(filter(copy(a:declarations), '!empty(v:val[1])'))
        \ ? {} : s:last_port(a:before, l:d.portList)
  if !empty(l:last)
    let l:line = a:before[l:last.line-1]
    let l:column = strdisplaywidth(matchstr(l:line, '^\s*\%(input\|output\|inout\)\s.\{-}\ze[a-zA-Z_][a-zA-Z0-9_$]*\s*\%(//.*\|/\*.*\)\=$'))
    let l:indent = l:last.line > l:d.portList.line ? matchstr(l:line, '^\s*') : '    '
    let l:body = []
    for [l:text, l:_] in a:declarations
      let l:type = l:indent . substitute(l:text, '\S\+$', '', '')
      call add(l:body, l:type . repeat(' ', l:column - strdisplaywidth(l:type)) . matchstr(l:text, '\S\+$'))
    endfor
    let l:body = "\n" . join(l:body, ",\n")
    let l:rest = strpart(l:line, l:last.col)
    let l:token = l:line[l:last.col-1]
    return l:rest =~# '^\s*$' ? [[l:last, l:token, ',' . l:body]]
          \ : s:rest_blank(l:rest) ? [[l:last, l:token, ','], [l:last, l:token, l:body]]
          \ : [[l:last, l:token, ',' . l:body . "\n"]]
  endif
  let l:more = l:d.portList isnot v:null && l:d.hasPorts
  let l:body = "\n" . join(s:list_lines(map(copy(a:declarations), '["    " . v:val[0], v:val[1]]'), l:more), "\n")
  if l:d.portList is v:null
    return [[l:d.header, ';', ' (' . l:body . "\n)", 1]]
  endif
  let l:at = s:list_start(a:before, l:d.portList)
  return [[l:at, l:at.token, l:body . (s:rest_blank(strpart(a:before[l:at.line-1], l:at.col)) ? '' : l:more ? "\n    " : "\n")]]
endfunction

" Where the last port of the list that opens at open ends (its last character),
" {} when the text around it is not that simple; a:1: nor with a macro for an item.
function! s:last_port(before, open, ...) abort
  let l:depth = 0
  let l:last = {}
  let l:comment = 0
  for l:n in range(a:open.line, len(a:before))
    let l:line = a:before[l:n-1]
    let l:i = l:n == a:open.line ? a:open.col - 1 : 0
    if !l:comment && l:line =~# '^\s*`\%(if\|els\|end\)'
      return {}
    endif
    while l:i < strlen(l:line)
      let l:two = strpart(l:line, l:i, 2)
      if l:comment
        let l:comment = l:two !=# '*/'
        let l:i += l:comment ? 1 : 2
        continue
      elseif l:two ==# '//'
        break
      elseif l:two ==# '/*'
        let l:comment = 1
        let l:i += 2
        continue
      endif
      let l:c = l:line[l:i]
      if l:c =~# '["\\]' || (a:0 && l:c ==# '`' && l:depth == 1)
        return {}
      elseif l:c =~# '[([{]'
        let l:depth += 1
      elseif l:c =~# '[])}]'
        let l:depth -= 1
        if !l:depth
          return empty(l:last) || cavim#inst#left_out(join(a:before[a:open.line-1 : l:last.line-2]
                \ + [strpart(a:before[l:last.line-1], 0, l:last.col)], "\n")) ? {} : l:last
        endif
      endif
      if l:c !~# '\s' && (l:depth > 1 || l:c !=# '(')
        let l:last = {'line': l:n, 'col': l:i + 1, 'uri': a:open.uri}
      endif
      let l:i += 1
    endwhile
  endfor
  return {}
endfunction

" Width of a row's wire or port in the module of leg i, step j.
function! s:route_width(plan, row, i, j) abort
  let l:s = a:plan.legs[a:i][a:j]
  let l:as = get(a:row.ends[a:i].port, 'as', '')
  if !empty(l:as)
    return {'text': '', 'after': {}, 'fixed': l:as =~# '\]$' ? 3 : 0}
  elseif l:s.boundary
    return s:range([a:row.ends[a:i]], [len(a:plan.legs[a:i]) - 1 - a:j], 1, 0)
  endif
  return s:range(a:row.ends, map(copy(a:plan.legs), 'len(v:val) - 1'), 0,
        \ min(map(copy(a:plan.legs), 'v:val[0].child.open.line')))
endfunction

function! s:route_notes(plan, rows) abort
  let l:notes = []
  for l:i in range(len(a:plan.legs))
    for l:j in range(len(a:plan.legs[l:i]))
      let l:s = a:plan.legs[l:i][l:j]
      for l:n in s:fixed_note(a:rows, {r -> s:route_width(a:plan, r, l:i, l:j)})
        call add(l:notes, l:s.module . ': ' . l:n)
      endfor
      if l:s.boundary
        let l:here = l:j ? a:plan.legs[l:i][l:j-1].child : {'uri': '', 'line': 0}
        let l:others = filter(copy(get(l:s.data, 'sites', [])), 'v:val.uri !=# l:here.uri || v:val.line != l:here.line')
        if !empty(l:others)
          call add(l:notes, printf('new ports of %s stay open at %d other instance(s): %s', l:s.module, len(l:others),
                \ join(map(l:others[:2], 'fnamemodify(cavim#lsp#fname_from_uri(v:val.uri), ":~:.") . ":" . v:val.line'), ', ')
                \ . (len(l:others) > 3 ? ', ...' : '')))
        endif
      endif
    endfor
  endfor
  return uniq(l:notes)
endfunction

function! s:route_edit(plan, selected) abort
  let l:changes = {}
  let l:changed = {}
  for l:i in range(len(a:plan.legs))
    let l:leg = a:plan.legs[l:i]
    for l:j in range(len(l:leg))
      let l:s = l:leg[l:j]
      let l:f = a:plan.files[l:s.file]
      let l:leaf = l:j == len(l:leg)-1
      let l:edits = []
      let l:decls = []
      let l:missing = []
      let l:taps = []
      let l:after = []
      let l:ports = s:port_style(l:f.before, l:s.data.portList)
      for l:r in a:selected
        let l:e = l:r.ends[l:i]
        let l:p = l:e.port
        let l:port = s:boundary_name(l:e, l:r.wire)
        let l:net = l:s.boundary ? l:port : l:r.wire
        let l:width = s:route_width(a:plan, l:r, l:i, l:j)
        let l:decl = (l:p.signed ? ' signed ' : ' ') . (empty(l:width.text) ? '' : l:width.text . ' ') . l:net
        if l:s.boundary
          call add(l:decls, [printf('%-*s', l:ports.width, l:p.direction . ' ')
                \ . (has_key(l:p, 'as') ? l:p.as . ' ' . l:net : s:port_kind(l:f.before, l:ports, l:p.direction) . l:decl), l:r.if])
        elseif !l:i
          call add(l:decls, [s:item_indent(l:f.before, l:s.child) . 'wire' . l:decl . ';', l:r.if])
          call add(l:after, l:width.after)
        endif
        if !l:leaf
          call add(l:missing, [l:port, l:net, l:r.if])
        elseif empty(l:e.binding)
          call add(l:missing, [l:p.name, l:net, l:r.if])
        elseif l:e.binding.kind ==# 'open'
          call add(l:edits, s:fill(l:f.before, l:e.binding.open, l:net, s:style(l:f.before, l:s.child)))
        elseif l:e.binding.kind ==# 'placeholder'
          call add(l:edits, [l:e.binding.place, l:p.name, l:net, 2])
        elseif l:e.binding.kind !=# 'same'
          call add(l:taps, [s:item_indent(l:f.before, l:s.child) . 'assign ' . l:net . ' = ' . l:r.tap . ';', l:r.if])
        endif
      endfor
      call s:insert_bindings(l:f.before, [l:s.child], [l:missing], l:edits)
      if l:s.boundary
        let l:edits += s:boundary_edits(l:s, l:f.before, l:decls, has_key(l:changed, l:s.module))
        let l:changed[l:s.module] = 1
      elseif !empty(l:decls)
        call add(l:edits, s:declare(l:f.before, l:s.data.header, l:after, map(copy(a:plan.legs), 'v:val[0].child'), s:lines(l:decls)))
      endif
      if !empty(l:taps)
        call add(l:edits, [l:s.data.endModule, 'endmodule', "\n" . join(s:lines(l:taps), "\n") . "\n", 1])
      endif
      let l:changes[l:f.uri] = get(l:changes, l:f.uri, []) + s:text_edits(l:f.before, l:f.uri, l:edits)
    endfor
  endfor
  return {'changes': l:changes}
endfunction

function! s:report(check, maps) abort
  let l:lines = a:check.header + ['Port checks only. No CDC sign-off.  q: close']
  for l:e in a:check.endpoints
    call add(l:lines, l:e.path . ' ' . l:e.role . ' ' . l:e.clock)
  endfor
  let l:lines += get(a:check.errors, '', []) + a:check.warnings
  for l:k in uniq(sort(keys(a:maps[0]) + keys(a:maps[1])))
    let l:ports = []
    let l:labels = []
    for l:m in a:maps
      if has_key(l:m, l:k)
        let l:p = l:m[l:k].port
        call add(l:ports, l:p)
        call add(l:labels, printf('%s %s (%d)', l:p.direction, l:p.type, l:p.bits))
      else
        call add(l:labels, 'missing')
      endif
    endfor
    let l:reason = s:compatible(l:ports)
    if l:reason ==# 'connected'
      let l:reason = 'connected by ' . l:ports[0].actual.expr
    endif
    call add(l:lines, l:k . '  ' . join(l:labels, ' / ') . (empty(l:reason) ? '' : '  ' . l:reason))
    let l:lines += get(a:check.errors, tolower(l:k), [])
  endfor
  let l:b = cavim#ui#scratch_buffer('CavimCheckGroup')
  call cavim#ui#set_lines(l:b, l:lines)
  call cavim#ui#show_in_split(l:b, 'bottom')
  setlocal wrap
  nnoremap <silent><buffer> q :close<CR>
  normal! gg
  return 1
endfunction

" What can be done when a module that gets new ports has several instances:
" the server describes it only when it is the only one below the top.
function! s:several_hint(error, root, export) abort
  let l:module = matchstr(a:error, 'exactly one elaborated instance (\zs[a-zA-Z0-9_$]\+')
  if empty(l:module)
    return ''
  endif
  let l:toml = cavim#eda#find_toml(expand('%:p'))
  let l:profile = empty(l:toml) ? '' : cavim#profile#selected(fnamemodify(l:toml, ':h'))
  if a:error =~# 'is not instantiated under the top' && !empty(l:profile)
    return printf("\nThe profile %s is selected, and nothing below its top uses %s: :cvprojectswitch selects another one (- for [design] alone).",
          \ l:profile, l:module)
  endif
  return printf("\nNew ports would go to every instance of %s.%s\nTo do it for all of them: set top = \"%s\" in [design] of %s, save it, run this again, set top back%s."
        \ . "\nThe preview then shows the widths for the default parameters of %s: check the numbers.",
        \ l:module, a:export ? '' : ' Single ports can be connected with :CvConnect.', a:root, cavim#eda#toml_name(l:toml),
        \ l:module ==# a:root ? '' : printf(' (%s must have only one %s below it)', a:root, l:module), a:root)
endfunction

function! cavim#group#route(args, export, ...) abort
  let l:args = split(a:args)
  let l:inspect = a:0 && a:1
  let l:name = l:inspect ? 'ConnectCheck' : a:export ? 'ConnectExport' : 'ConnectGroup'
  let l:root = cavim#instpath#cursor_module()
  let l:uri = cavim#lsp#buffer_uri()
  let l:paths = []
  let l:groups = []
  try
    let l:requested = ''
    if l:inspect
      if len(l:args) == 3
        let l:requested = tolower(remove(l:args, 0))
      endif
      if len(l:args) != 2
        throw 'Group: usage :CvConnectCheck [axi|apb|axis|stream] U_A.out U_B.in'
      endif
    elseif a:export && len(l:args) == 1
      let l:prefix = ''
    elseif len(l:args) != (a:export ? 2 : 3) || l:args[-1] !~# s:id
      throw 'Group: usage :CvConnect' . (a:export ? 'Export U_A.U_SRC.out out, or U_A.port [name] for one port' : 'Group U_A.out U_B.in name')
    else
      let l:prefix = remove(l:args, -1)
    endif
    if empty(l:root)
      throw 'Group: place cursor inside the parent module'
    endif
    for l:arg in l:args
      let l:path = split(l:arg, '\.', 1)
      if len(l:path) > 2 && l:path[0] ==# l:root
        call remove(l:path, 0)
      endif
      if len(l:path) < 2 || !empty(filter(copy(l:path), 'v:val !~# s:id'))
        throw 'Group: invalid instance.group path ' . l:arg
      endif
      call add(l:groups, remove(l:path, -1))
      call add(l:paths, l:path)
    endfor
    let l:plan = s:route_plan(l:uri, l:root, l:paths, a:export, l:inspect)
    let l:maps = s:route_maps(l:plan, l:groups)
    for l:i in range(len(l:groups))
      if empty(l:maps[l:i])
        let l:child = l:plan.legs[l:i][-1].child
        if a:export
          throw s:no_port(l:child, l:groups[l:i])
        endif
        throw 'Group: no matching fields at ' . l:child.path . '.' . l:groups[l:i] . s:groups_there([l:child], [l:groups[l:i]])
      endif
      let [l:key, l:entry] = len(l:maps[l:i]) == 1 ? items(l:maps[l:i])[0] : ['', {}]
      if has_key(l:entry, 'whole') && l:groups[l:i][-strlen(l:key) - 1 :] ==# '_' . l:key
        " bus_out_if is the field `if` of bus_out, which tells the role.
        let l:groups[l:i] = l:groups[l:i][: -strlen(l:key) - 2]
      endif
    endfor
    if a:export && empty(l:prefix)
      if !has_key(values(l:maps[0])[0], 'whole')
        throw printf('Group: %s is a group, name its new ports: :CvConnectExport %s NAME', l:groups[0], l:args[0])
      endif
      let l:prefix = l:groups[0]
    endif
    if a:export
      call s:wired_already(l:plan.legs[0][-1], l:maps[0], l:prefix)
    endif
    let l:check = cavim#protocol#check(l:plan.legs, l:groups, l:maps, l:requested)
    for l:s in flattennew(l:plan.legs)
      let l:check.warnings += filter(copy(l:s.data.notes), 'index(l:check.warnings, v:val) < 0')
    endfor
    if l:inspect
      return s:report(l:check, l:maps)
    endif
    let l:rows = s:route_rows(l:plan, l:maps, l:prefix)
    if empty(l:rows)
      throw 'Group: no matching fields' . s:groups_there(map(copy(l:plan.legs), 'v:val[-1].child'), l:groups)
    endif
    let l:check.warnings += s:conditions(map(copy(l:plan.legs), 'map(copy(v:val), ''{"uri": v:val.data.header.uri, "module": v:val.module, "name": split(v:val.child.path, "\\.")[-1], "inst": v:val.child, "around": v:val.around}'')'), l:rows, a:export)
    let l:check.warnings += s:route_notes(l:plan, l:rows)
    let l:win = win_getid()
    try
      let l:selected = s:choose(l:rows, l:name . ' ' . a:args, l:check, l:plan)
    finally
      call cavim#ui#close_preview()
      call win_gotoid(l:win)
    endtry
    if empty(l:selected)
      call cavim#ui#echo(l:name . ': nothing changed', 'None')
      return 0
    endif
    if cavim#config().clock_domains !=# l:check.domains || cavim#lsp#buffer_uri() !=# l:uri || s:route_plan(l:uri, l:root, l:paths, a:export, 0) !=# l:plan
      throw 'Group: design changed after preview, nothing applied'
    endif
    let l:edit = s:route_edit(l:plan, l:selected)
    return cavim#connect#apply_plan(a:args, l:plan.files, l:edit)
  catch /^Group:/
    call cavim#ui#warn(l:name . strpart(v:exception, 5) . s:several_hint(v:exception, l:root, a:export))
    return 0
  endtry
endfunction

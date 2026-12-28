" Same-parent, exported and cross-hierarchy groups. The server owns syntax and elaboration.
" Keep the plan inert until the whole selected set passes a second check.
let s:id = '^[A-Za-z_][A-Za-z_0-9$]*$'
let s:conditional = ' has every connection inside `ifdef, connect one outside it first'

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
      throw 'Group: no compilation group for this file, check lazyverilog.toml and filelist'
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
    if empty(l:e.key) || l:e.port.name !~# s:id || has_key(l:fields, l:e.key)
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

function! s:declare(header, after, lines) abort
  let l:at = s:declare_at(a:header, a:after)
  return [l:at, get(l:at, 'token', ';'), "\n" . join(a:lines, "\n") . "\n"]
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

" New connections that would break the instance when another configuration is
" on: a second `.port()`, or a comma next to nothing.
function! s:other_configuration(insts, ends) abort
  for l:i in range(len(a:ends))
    if !empty(a:ends[l:i].binding)
      continue
    elseif index(get(a:insts[l:i], 'off', []), '.' . a:ends[l:i].port.name) >= 0
      return '.' . a:ends[l:i].port.name . ' is connected in another `ifdef configuration'
    elseif get(a:insts[l:i], 'conditional', 0)
      return split(a:insts[l:i].path, '\.')[-1] . s:conditional
    endif
  endfor
  return ''
endfunction

function! s:check(row, insts, symbols, source) abort
  let l:problem = s:compatible(map(copy(a:row.ends), 'v:val.port'))
  if empty(l:problem)
    let l:problem = s:verilog(a:row.ends[0].port, [expand('%')])
  endif
  if empty(l:problem)
    let l:problem = s:other_configuration(a:insts, a:row.ends)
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
  if index(a:symbols, a:row.wire) >= 0 || a:source =~# '\V\<' . a:row.wire . '\>'
    return 'name in use / possible driver'
  endif
  return ''
endfunction

function! s:plan(data, names, groups, prefix, before) abort
  let l:inst = copy(a:data.instances)
  if split(l:inst[0].path, '\.')[-1] !=# a:names[0]
    call reverse(l:inst)
  endif
  let [l:left, l:right] = s:same_case([s:fields(l:inst[0], a:groups[0], a:data), s:fields(l:inst[1], a:groups[1], a:data)])
  let l:source = join(a:before, "\n")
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
      let l:row.status = s:check(l:row, l:inst, a:data.symbols, l:source)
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
  call add(l:edits, s:declare(a:header, map(copy(a:selected), 'v:val.width.after'), s:lines(l:decls)))
  return {'changes': {a:uri : s:text_edits(a:before, a:uri, l:edits)}}
endfunction

" New connections go behind the last one, as a person writes them, else (`ifdef or
" a macro in the list, a conditional one, a last one that synthesis leaves out) in
" front of the first.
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
      call map(l:items, '[l:style.indent . v:val[0], v:val[1]]')
      call add(a:edits, [l:at, '(', "\n" . join(s:list_lines(l:items, l:more), "\n")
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
" module and instance name.
function! s:conditions(legs, rows, export) abort
  let l:rows = filter(copy(a:rows), 'has_key(v:val, "ends")')
  let l:all = []
  for l:i in range(len(empty(l:rows) ? [] : a:legs))
    let l:s = a:legs[l:i][-1]
    let l:r = s:ask_conditions(l:s, map(copy(l:rows), 'v:val.ends[l:i].port.name'),
          \ map(filter(copy(l:rows), 'has_key(v:val, "tap")'), 'v:val.tap'), [])
    for l:row in l:rows
      let l:e = l:row.ends[l:i]
      let l:port = get(l:r.ports, l:e.port.name, [])
      let l:here = get(l:r.connected, l:e.port.name, [])
      let l:if = l:port + (a:export ? l:here : [])
      if get(l:e.binding, 'kind', '') ==# 'named'
        let l:if += get(l:r.declared, get(l:row, 'tap', ''), [])
      endif
      let l:row.if = get(l:row, 'if', []) + filter(l:if, 'index(get(l:row, "if", []), v:val) < 0')
      let l:row.around = get(l:row, 'around', []) + [l:port + l:here]
      let l:row.always = get(l:row, 'always', []) + [empty(l:port)]
    endfor
  endfor
  for l:row in l:rows
    let l:row.if = filter(copy(l:row.if), 'index(l:row.if, v:val) == v:key')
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
        let l:row.status = printf('.%s() stands outside %s, delete it first', l:e.port.name, join(l:row.if))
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
    let l:check.warnings += s:conditions(map(copy(l:inst), '[{"uri": l:query[0], "module": l:query[1], "name": split(v:val.path, "\\.")[-1]}]'), l:rows, 0)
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
      call add(l:leg, l:s)
      let l:mod = l:s.child.module
      let l:base = l:s.child.path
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
    let l:problem = s:other_configuration([l:leg[-1].child], [l:end])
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
    let a:row.tap = l:old
    let a:row.label .= '  keep driver ' . l:old
  endfor
  return ''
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
  let l:at = l:d.portList
  return [[l:at, '(', l:body . (s:rest_blank(strpart(a:before[l:at.line-1], l:at.col)) ? '' : l:more ? "\n    " : "\n")]]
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
        call add(l:edits, s:declare(l:s.data.header, l:after, s:lines(l:decls)))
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
  return printf("\nNew ports would go to every instance of %s.%s\nTo do it for all of them: set top = \"%s\" in [design] of lazyverilog.toml, save it, run this again, set top back%s."
        \ . "\nThe preview then shows the widths for the default parameters of %s: check the numbers.",
        \ l:module, a:export ? '' : ' Single ports can be connected with :CvConnect.', a:root,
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
    let l:check.warnings += s:conditions(map(copy(l:plan.legs), 'map(copy(v:val), ''{"uri": v:val.data.header.uri, "module": v:val.module, "name": split(v:val.child.path, "\\.")[-1]}'')'), l:rows, a:export)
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

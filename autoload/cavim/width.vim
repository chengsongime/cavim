" Keep elaborated data request-local. An instance's overrides can change in
" another buffer even when the module under the cursor has not changed.
" With 'names' only `path` and `module` of each (all of it from an older server).
function! cavim#width#query(uri, paths, ...) abort
  let l:r = cavim#lsp#execute('lazyverilog.instanceWidths', [a:uri, join(a:paths, "\n")] + a:000)
  let l:out = {}
  if l:r.ok && type(l:r.result) == v:t_dict
    for l:i in get(l:r.result, 'instances', [])
      let l:out[l:i.path] = l:i
    endfor
  endif
  return l:out
endfunction

" [type, bits, both of an argument] as shown: what is written, and what it comes
" to when that says more than the written text; signed only is worth a word.  Of
" hundreds of ports most have one of a few types: each is worked out once.
let s:types = {}
function! s:type(t, ...) abort
  let l:decl = a:0 ? a:1 : a:t.type
  let l:key = a:0 . a:t.signed . ' ' . a:t.bits . ' ' . l:decl . "\n\n" . a:t.type
  if !has_key(s:types, l:key)
    if len(s:types) > 5000
      let s:types = {}
    endif
    let s:types[l:key] = s:type_of(a:t, l:decl, a:0)
  endif
  return s:types[l:key]
endfunction

function! s:type_of(t, decl, declared) abort
  let l:decl = substitute(a:decl, '[ \t\n]\+', ' ', 'g')
  if !a:t.bits
    return [(a:declared ? l:decl . ' -> ' : '') . '? (unresolved)', '', '  ? (unresolved)']
  endif
  let l:type = substitute(a:t.type, '\n', ' ', 'g')
  let l:same = substitute(l:decl, '\s\+', '', 'g') ==# substitute(l:type, '\s\+', '', 'g')
  let l:shown = l:same ? l:decl : l:decl . ' -> ' . l:type
  let l:bits = printf('%d %s%s', a:t.bits, a:t.bits == 1 ? 'bit' : 'bits', a:t.signed ? ', signed' : '')
  " The ranges of a slice are in its text; an enum, a struct or no type are news.
  return [l:shown, l:bits,
        \ l:bits . (l:shown =~# '^\%(logic\|reg\|bit\)\%( signed\)\=\%(\[[-0-9:]*\]\)\=$' ? '' : '  ' . l:shown)]
endfunction

function! s:mismatch(src, dst) abort
  return a:src && a:dst && a:src != a:dst
        \ ? printf('WIDTH MISMATCH: %d -> %d bits', a:src, a:dst) : ''
endfunction

" The cells of a port: direction, name, type, bits, then those of its argument.
function! s:port(p) abort
  let l:cells = [a:p.direction, a:p.name] + s:type(a:p, a:p.decl)[:1]
  if !has_key(a:p, 'actual')
    return l:cells
  endif
  let l:x = a:p.actual
  let l:cells += ['| ' . (l:x.expr =~# '[\t\n]' ? substitute(l:x.expr, '[\t\n]', ' ', 'g') : l:x.expr)]
  if l:x.implicit
    return l:cells + ['(implicit net)']
  endif
  let l:cells += [s:type(l:x)[2]]
  if a:p.bits == l:x.bits
    return l:cells
  endif
  let l:warn = a:p.direction ==# 'output' ? s:mismatch(a:p.bits, l:x.bits) : s:mismatch(l:x.bits, a:p.bits)
  return empty(l:warn) ? l:cells : l:cells + [l:warn]
endfunction

" Rows of cells as lines, the cells of a column below each other.
function! s:aligned(rows) abort
  let l:formats = ['']
  let l:before = ''
  for l:i in range(max(map(copy(a:rows), 'len(v:val)')))
    let l:formats += [l:before . '%S']
    let l:before .= '%-' . max(map(copy(a:rows), 'strdisplaywidth(get(v:val, l:i, ""))')) . 'S  '
  endfor
  return map(copy(a:rows), 'trim(call("printf", [l:formats[len(v:val)]] + v:val), " ", 2)')
endfunction

" Whether the text of module has an instance of that name.
function! s:instantiated(uri, module, name) abort
  if a:name !~# '^\h'
    return 0
  endif
  let l:r = cavim#lsp#execute('lazyverilog.singleInterface', [a:uri, a:name, a:module])
  return l:r.ok && type(l:r.result) == v:t_dict && has_key(l:r.result, 'inst')
endfunction

" The paths below the top that is set, as :CvPath offers them; all when none is
" set, or the module is not used there.
function! s:in_tops(uri, idx, paths) abort
  let l:tops = cavim#instpath#find(a:uri, '', {'roots': get(a:idx, 'roots', []), 'groups': [], 'complete': 1}).tops
  let l:in = filter(copy(a:paths), 'index(l:tops, matchstr(v:val, "^[^.]*")) >= 0')
  return empty(l:in) ? a:paths : l:in
endfunction

" The path of the instance at the cursor, else of the module around it; '' for
" none, and s:none says why when it is not that nobody chose one.
function! s:cursor(uri, hover) abort
  let l:m = cavim#instpath#cursor_module()
  if empty(l:m)
    return ''
  endif
  let l:known = cavim#instpath#known(a:uri, l:m)
  let l:idx = cavim#index#groups(a:uri, ['parent:' . l:m])
  let l:here = filter(copy(get(l:idx, 'groups', [])), 'v:val.parent_module ==# l:m && v:val.file_uri ==# a:uri'
        \ . ' && v:val.line <= line(".") && line(".") <= get(v:val, "end_line", v:val.line)')
  let l:paths = map(filter(cavim#instpath#resolved(a:uri, l:idx, l:here),
        \ 'empty(l:known) || index(l:known, v:val[1]) >= 0'), 'v:val[0]')
  if empty(l:paths)
    " The module around the cursor is not the answer about an instance in it,
    " also when it is in a branch that is not elaborated.
    let l:word = expand('<cword>')
    if !empty(l:here) || !a:hover && s:instantiated(a:uri, l:m, l:word)
      let s:none = 'no elaborated instance ' . (empty(l:here) ? l:word : 'at the cursor')
            \ . ' in ' . (len(l:known) == 1 ? l:known[0] : l:m)
      return ''
    endif
    if !empty(l:known)
      let l:paths = l:known
    else
      let l:idx = cavim#index#module(a:uri, l:m)
      let l:paths = map(cavim#instpath#resolved(a:uri, l:idx, get(l:idx, 'groups', [])), 'v:val[0]')
    endif
    if empty(l:paths)
      let l:paths = [l:m]
    endif
    if a:hover && len(l:paths) > 1 && getline('.') !~# '\<\%(input\|output\|inout\|parameter\|localparam\)\>'
      return ''
    endif
  endif
  if empty(l:known) && len(l:paths) > 1
    let l:paths = s:in_tops(a:uri, l:idx, l:paths)
  endif
  " At a module the list tells where it is used: that is not left out.
  if len(l:paths) == 1 || !empty(l:here) && s:alike(a:uri, l:paths)
    return l:paths[0]
  endif
  let l:n = cavim#ui#select(l:paths, 'Inspect instance:')
  return l:n < 0 ? '' : l:paths[l:n]
endfunction

" Whether all of paths have the same values and widths, as the instances below
" two equal dies: which one is meant makes no difference then.  The popup says
" how many they are (s:others).
function! s:alike(uri, paths) abort
  if len(a:paths) > 64
    return 0
  endif
  let l:all = cavim#width#query(a:uri, a:paths)
  let l:first = get(l:all, a:paths[0], {})
  if empty(l:first)
    return 0
  endif
  let l:first = s:values(l:first)
  for l:path in a:paths[1:]
    if s:values(get(l:all, l:path, {})) !=# l:first
      return 0
    endif
  endfor
  let s:others = len(a:paths) - 1
  return 1
endfunction

function! s:values(inst) abort
  return filter(copy(a:inst), {k, _ -> index(['module', 'params', 'ports', 'interfaces'], k) >= 0})
endfunction

" In a tree whose root is no top the index has no path of its rows, and they
" lack the generate block names: go down from the root, elaborated by itself.
function! s:below(uri, path) abort
  let l:names = split(a:path, '\.')
  let l:now = [l:names[0]]
  for l:name in l:names[1:]
    if empty(l:now)
      break
    endif
    let l:now = filter(sort(keys(cavim#width#query(a:uri, map(l:now, 'v:val . ".*"'), 'names'))),
          \ 'matchstr(v:val, ''[^.[]*\ze\%(\[[^.]*\)\=$'') ==# matchstr(l:name, ''^[^[]*'')')
  endfor
  let l:i = len(l:now) < 2 ? 0 : cavim#ui#select(l:now, a:path . ' is in a generate loop or an array; which one?')
  return l:i < 0 ? '' : get(l:now, l:i, a:path)
endfunction

function! s:row() abort
  let l:data = b:cavim_rtltree_line_data
  let l:path = cavim#instpath#tree_path(l:data, line('.') - 1)
  if get(b:, 'cavim_rtltree_command', '') ==# 'lazyverilog.rtlTree' && !get(b:, 'cavim_rtltree_root_is_top', 1)
    return s:below(cavim#lsp#buffer_uri(b:cavim_rtltree_source_buf), l:path)
  endif
  return empty(l:path) || get(b:, 'cavim_rtltree_command', '') !=# 'lazyverilog.rtlTree' ? l:path
        \ : cavim#instpath#row(l:path, l:data[line('.') - 1].name)
endfunction

function! cavim#width#show(path, hover) abort
  let l:tree = exists('b:cavim_rtltree_source_buf')
  let l:uri = cavim#lsp#buffer_uri(get(b:, 'cavim_rtltree_source_buf', bufnr('%')))
  let s:none = 'no instance selected'
  let s:others = 0
  let l:path = !empty(a:path) ? a:path : l:tree ? s:row() : s:cursor(l:uri, a:hover)
  let l:i = empty(l:path) ? {} : get(cavim#width#query(l:uri, [l:path]), l:path, {})
  let l:word = expand('<cword>')
  let l:lines = []
  if !empty(l:i)
    call add(l:lines, (l:path ==# l:i.module ? l:path : l:path . ' (' . l:i.module . ')')
          \ . (s:others ? printf(', %d more with the same values', s:others) : ''))
    let l:rows = []
    let l:above = 0
    let l:match = l:word ==# l:i.module || l:word ==# split(l:path, '\.')[-1]
    for l:p in l:i.params
      let l:match = l:match || l:word ==# l:p.name
      call add(l:lines, l:p.name . ': ' . (empty(l:p.override) && l:p.value ==# l:p.default
            \ ? l:p.value . ' (default)'
            \ : 'default ' . l:p.default . (empty(l:p.override) ? '' : ' -> override ' . l:p.override)
            \ . ' -> ' . (empty(l:p.value) ? '? (unresolved)' : l:p.value)))
    endfor
    for l:p in l:i.ports
      if l:word ==# l:p.name || (!empty(l:word) && matchstr(get(get(l:p, 'actual', {}), 'expr', ''), '^\h\w*') ==# l:word)
        let l:match = 1
        let l:above = 1
        call insert(l:rows, s:port(l:p))
      else
        call add(l:rows, s:port(l:p))
      endif
    endfor
    let l:rows = s:aligned(l:rows)
    " The port at the cursor above the parameters.
    let l:first = l:above
    let l:lines = l:lines[:0] + (l:first ? l:rows[:0] : []) + l:lines[1:] + l:rows[l:first :]
    for l:p in get(l:i, 'interfaces', [])
      let l:here = !empty(l:word) && (l:word ==# l:p.name || matchstr(l:p.expr, '^\h\w*') ==# l:word)
      let l:match = l:match || l:here
      call insert(l:lines, 'interface ' . l:p.name . '  ' . l:p.type . '  |  '
            \ . (empty(l:p.expr) ? '? (not connected)' : l:p.expr), l:here ? 1 : len(l:lines))
    endfor
  endif
  if a:hover && (empty(l:i) || !l:match)
    LspHover
    return 0
  endif
  if empty(l:i) && empty(a:path) && l:tree && !empty(l:path) && !get(b:, 'cavim_rtltree_root_is_top', 1)
    let l:root = matchstr(l:path, '^[^.]*')
    call cavim#ui#warn('CvWidth: ' . l:path . ' is not elaborated: this tree starts at ' . l:root
          \ . ', which is no top, with its default parameters. K on the instance in the source asks for one in the design',
          \ 'CvWidth: press K on the instance in the source: this tree starts at ' . l:root . ', which is no top')
    return 0
  endif
  if empty(l:i)
    call cavim#ui#warn('CvWidth: ' . (empty(l:path) ? s:none : 'no elaborated instance ' . l:path))
    return 0
  endif
  let l:height = max([4, &lines / 2])
  return popup_atcursor(map(l:lines, 'substitute(v:val, ''\n'', '' '', ''g'')'),
        \ {'moved': 'any', 'border': [], 'padding': [0,1,0,1], 'filter': function('s:popup_key'),
        \ 'title': len(l:lines) > l:height ? printf(' %d lines: Ctrl-F, Ctrl-B ', len(l:lines)) : '',
        \ 'maxheight': l:height, 'maxwidth': max([30, &columns - 6])})
endfunction

" The keys that scroll the popup, those of the server's own hover.
function! s:popup_key(win, key) abort
  if a:key ==# "\<Esc>"
    call popup_close(a:win)
    return 1
  elseif index(["\<C-E>", "\<C-D>", "\<C-F>", "\<PageDown>", "\<C-Y>", "\<C-U>", "\<C-B>", "\<PageUp>",
        \ "\<C-Home>", "\<C-End>"], a:key) < 0
    return 0
  endif
  call win_execute(a:win, 'normal! ' . a:key)
  return 1
endfunction

function! cavim#width#route(uri, src, output, dst, input) abort
  let l:data = cavim#width#query(a:uri, [a:src, a:dst])
  let l:result = {'lines': [], 'range': '', 'warning': ''}
  let l:bits = []
  let l:types = []
  let l:unresolved = []
  for [l:path, l:name] in [[a:src, a:output], [a:dst, a:input]]
    let l:bits_here = 0
    for l:p in get(get(l:data, l:path, {}), 'ports', [])
      if l:p.name ==# l:name
        let l:bits_here = l:p.bits
        " Compare the proposed endpoints, not a literal being replaced.
        call add(l:result.lines, l:path . '.' . l:name . '  ' . trim(join(s:type(l:p)[:1], '  ')))
        call add(l:types, cavim#protocol#type(l:p))
        if !l:p.bits
          call add(l:unresolved, l:path . '.' . l:name . ' ' . l:p.decl)
        endif
        if len(l:types) == 1
          let l:result.range = l:p.range
        endif
        break
      endif
    endfor
    call add(l:bits, l:bits_here)
  endfor
  let l:result.warning = s:mismatch(l:bits[0], l:bits[1])
  if !empty(l:unresolved)
    let l:result.warning = 'WIDTH UNRESOLVED: ' . join(l:unresolved, ', ')
  elseif empty(l:result.warning) && len(l:types) == 2 && l:types[0] !=# l:types[1]
    let l:result.warning = 'TYPE MISMATCH: ' . join(l:types, ' -> ')
  endif
  if !empty(l:result.warning)
    call insert(l:result.lines, l:result.warning)
  endif
  return l:result
endfunction

function! cavim#width#autowire(uri, preview) abort
  let l:m = cavim#instpath#cursor_module()
  if empty(l:m)
    return []
  endif
  let l:data = cavim#width#query(a:uri, [get(cavim#instpath#known(a:uri, l:m), 0, l:m) . '.*'])
  let l:lines = []
  let l:plan = join(a:preview, "\n")
  for l:key in sort(keys(l:data))
    for l:p in l:data[l:key].ports
      let l:expr = get(get(l:p, 'actual', {}), 'expr', '')
      if l:expr =~# '^\h\w*$' && l:plan =~# '\<' . l:expr . '\>'
        call add(l:lines, l:key . '  ' . join(s:port(l:p), '  '))
      endif
    endfor
  endfor
  return l:lines
endfunction

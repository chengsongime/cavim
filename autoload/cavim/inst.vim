" Instantiate a module (review item 28).
"
"   - Completion: a module name the server completes, typed alone on a line
"     of a module body, becomes `MOD U_MOD ();` and is expanded by AutoInst;
"     the cursor lands on the instance name.  Option inst_complete = 0 keeps
"     the plain name.
"   - :cvinst <module> [instance]: the same at the cursor line (a blank line is
"     used, otherwise a new line below); the module name completes.
" The instance name defaults to option inst_name, 'U_{MODULE}' ({MODULE}:
" the module name in upper case, {module}: as written).

if exists('g:autoloaded_cavim_inst')
  finish
endif
let g:autoloaded_cavim_inst = 1

function! cavim#inst#default_name(module) abort
  let l:tpl = get(cavim#config(), 'inst_name', 'U_{MODULE}')
  let l:module = cavim#names#plain(a:module)
  let l:name = substitute(l:tpl, '\C{MODULE}', toupper(l:module), 'g')
  let l:name = substitute(l:name, '\C{module}', l:module, 'g')
  let l:user = get(g:, 'cavim', {})
  let l:pattern = type(l:user) == v:t_dict && has_key(l:user, 'inst_name') ? ''
        \ : s:pattern(cavim#toml#value(expand('%:p'), 'lint.naming', 'instance_pattern'))
  if !empty(l:pattern)
    for l:try in [l:name, 'i_' . l:module, 'u_' . l:module]
      if l:try =~# l:pattern
        return l:try
      endif
    endfor
  endif
  return l:name
endfunction

" The pattern of a name as it is written, not as a part of a longer one.
function! s:whole(name) abort
  return a:name =~# '^\\' ? '\V' . escape(a:name, '\') . '\m\%(\s\|$\)\@=' : '\<' . escape(a:name, '\$.*[]~^') . '\>'
endfunction

" The regular expression of a lazyverilog.toml for Vim; '' when it has something
" that is not the same there.
function! s:pattern(regex) abort
  if a:regex =~# '(?[^:]\|\\[^dwsDWS.\\$^|()[\]{}*+?-]\|\[[^]]*\\'
    return ''
  endif
  let l:vim = substitute(substitute(a:regex, '(?:', '%(', 'g'), '\[[^]]*\]\|%(\|[<>=@%~&]', '\=submatch(0) =~# "^\\[\\|^%($" ? submatch(0) : "\\" . submatch(0)', 'g')
  try
    call match('', '\v\C' . l:vim)
    return '\v\C' . l:vim
  catch /^Vim\%((\a\+)\)\=:E/
    return ''
  endtry
endfunction

" Module names of the project that start with a:1 (default all), sorted.
function! cavim#inst#modules(...) abort
  let l:prefix = get(a:, 1, '')
  if cavim#lsp#has_command('moduleNames')
    let l:r = cavim#lsp#execute('lazyverilog.moduleNames', [l:prefix])
    return l:r.ok && type(l:r.result) == v:t_dict ? get(l:r.result, 'modules', []) : []
  endif
  " An older server: the symbol list, which has at most 100 names.
  let l:reply = cavim#lsp#rpc('workspace/symbol', {'query': l:prefix}, {'handleError': 0})
  let l:names = {}
  for l:s in get(l:reply, 'result', []) is v:null ? [] : get(l:reply, 'result', [])
    if type(l:s) == v:t_dict && get(l:s, 'kind', 0) == 2 && stridx(l:s.name, l:prefix) == 0
      let l:names[l:s.name] = 1
    endif
  endfor
  return sort(keys(l:names))
endfunction

function! cavim#inst#complete(lead, line, pos) abort
  if strpart(a:line, 0, a:pos) =~# '^\s*\S\+\s\+\S\+\s\+'
    return []
  endif
  return cavim#inst#modules(a:lead)
endfunction

" Line lnum becomes `<indent>MOD INST ();` and AutoInst fills it in.
" Returns 1 when AutoInst expanded it.  When there is no such module it says why
" and puts back what was there: the line a:1, or none for v:null.  On a blank line
" a:1 the instance is kept apart from its neighbours.
function! cavim#inst#expand(lnum, module, inst, ...) abort
  let l:indent = matchstr(getline(a:lnum), '^\s*')
  let l:before = a:0 ? a:1 : getline(a:lnum)
  let l:why = ''
  let l:module = trim(cavim#names#text(a:module))
  call setline(a:lnum, l:indent . l:module . ' ' . a:inst . ' ();')
  let l:bnr = bufnr('%')
  call cavim#lsp#wait_parsed(l:bnr)
  let l:params = {
        \ 'textDocument': {'uri': cavim#lsp#buffer_uri(l:bnr)},
        \ 'range': {'start': {'line': a:lnum - 1, 'character': len(l:indent)},
        \           'end': {'line': a:lnum - 1, 'character': len(l:indent)}},
        \ 'context': {'diagnostics': []}}
  let l:action = {}
  " Right after the edit the server may still answer for the old text.
  for l:try in range(10)
    let l:reply = cavim#lsp#rpc('textDocument/codeAction', l:params, {'handleError': 0})
    let l:found = filter(copy(get(l:reply, 'result', []) is v:null ? [] : get(l:reply, 'result', [])),
          \ 'type(v:val) == v:t_dict && get(v:val, "title", "") =~# "^AutoInst"
          \  && !has_key(v:val, "disabled")')
    if !empty(l:found)
      let l:action = l:found[0]
      break
    endif
    let l:why = cavim#inst#absent(a:module)
    if !empty(l:why) && l:why !~# 'still being indexed'
      break
    endif
    call cavim#lsp#pause(l:try, 200)
  endfor
  " (Before the edit: the server answers at once.)
  let l:files = empty(l:action) ? [] : s:files_of(a:module)
  let l:ok = !empty(l:action) && cavim#codeaction#execute(l:action, a:lnum, a:lnum) > 0
  if empty(l:action) && empty(l:why)
    let l:why = s:broken_above(a:lnum)
  endif
  if !l:ok && !empty(l:why)
    if l:before is v:null
      silent call deletebufline('%', a:lnum)
      call cursor(a:lnum - 1, 1)
    else
      call setline(a:lnum, l:before)
      call cursor(a:lnum, 1)
    endif
    call cavim#ui#warn('Inst: ' . l:why)
    return 0
  endif
  " The cursor on the instance name, behind the parameters if there are any.
  call cursor(a:lnum, 1)
  let l:hit = search('\C\%' . a:lnum . 'l' . s:whole(l:module) . '\_.\{-}\zs\.\@1<!' . s:whole(a:inst) . '\_s*\%((\|\[\|;\|$\)', 'cW')
  if l:hit == 0
    call cursor(a:lnum, len(l:indent) + len(l:module) + 2)
  endif
  if l:ok
    let b:cavim_inst_tab = {'lnum': a:lnum, 'module': l:module, 'name_lnum': line('.')}
    call s:tab_mark(a:lnum, len(l:indent) + 1, len(l:module))
    call s:shorten(line('.'))
    if a:0 && a:1 isnot v:null && a:1 !~# '\S'
      call s:keep_apart()
    endif
  endif
  " The last thing done: an edit behind it clears the line it stands on.
  if !l:ok
    call cavim#ui#warn('Inst: AutoInst found no ports for ' . a:module)
    return 0
  endif
  " (It is written: what the names and the parameters are, no fault.)
  call s:written(a:module, b:cavim_inst_tab.lnum, 'Inst ', matchstr(l:action.title,
        \ '^AutoInst: expand \S\+, \zs\%(default kept for\|connected by name:\) .*'), l:files)
  return l:ok
endfunction

" Says what is to know of an instance just written from line lnum on: which ports the
" module has under `ifdef, as the list has them without it and has none of a branch
" that is off; and a:also.  a:1: the files of the module.
function! s:written(module, lnum, who, also, ...) abort
  let l:there = []
  let l:header = cavim#inst#header(a:module, {-> extend(l:there, s:connected(a:module, a:lnum) ?? [])}, [], a:0 ? a:1 : s:files_of(a:module))
  if empty(l:header) || empty(filter(copy(l:header.ports), 'v:val !=# [[]]')) && empty(l:header.brought) && empty(l:header.made)
    if !empty(a:also)
      call cavim#ui#result(a:who . a:module . ': ' . a:also, 'None')
    endif
    return
  endif
  let l:place = cavim#inst#place_at(cavim#inst#places(getline(1, a:lnum)), a:lnum - 1, 0)
  " (Not under a macro that the module's file always defines: it may not be defined here.)
  let l:on = filter(cavim#inst#by_condition(l:header, l:there, l:place), '!empty(v:val[0].put)')
  let l:off = filter(cavim#inst#by_condition(l:header, filter(copy(l:header.names), 'index(l:there, v:val) < 0'), l:place), '!empty(v:val[0].put)')
  let l:texts = []
  for l:max in [999, 2]
    let l:put = map(copy(l:on), {_, g -> (g[0].made || g[0].own ? 'check ' : 'put ') . cavim#inst#names(g[1], l:max)
          \ . (g[0].made ? ', maybe under ' : g[0].own ? ', under ' : ' under ') . g[0].put
          \ . (g[0].own ? ' that its file defines itself' : g[0].made ? '' : ' by hand')})
    let l:not = map(copy(l:off), {_, g -> cavim#inst#names(g[1], l:max) . ' (' . g[0].put . ')'})
    let l:texts += [join((empty(l:put) ? [] : [join(l:put, ', ') . ', as in the module'])
          \ + (empty(l:not) ? [] : ['not written, off now: ' . join(l:not, ', ')]) + (empty(a:also) ? [] : [a:also]), '; ')]
  endfor
  if !empty(l:texts[0])
    call cavim#ui#result(a:who . a:module . ': ' . l:texts[0], empty(l:on) ? 'None' : 'WarningMsg', a:who . a:module . ': ' . l:texts[1])
  endif
endfunction

" The same around the code action AutoInst, for an instance without connections: others
" get the `ifdef from it.  Before it: the first line of such an instance at line lnum,
" or 0; behind it with that line.
function! cavim#inst#autoinst_empty(title, lnum) abort
  let l:module = matchstr(a:title, '^AutoInst: expand \zs[^ ,]\+')
  let l:from = empty(l:module) ? 0 : a:lnum
  try
    while l:from > 0 && index(map(matchstrlist([getline(l:from)], s:token), 'substitute(v:val.text, "^\\\\", "", "")'), l:module) < 0
      let l:from -= 1
    endwhile
    return l:from > 0 && string(s:connected(l:module, l:from)) ==# '[]' ? l:from : 0
  catch /^Vim\%((\a\+)\)\=:E363:/
    " A line too long for the pattern.
    return 0
  endtry
endfunction

function! cavim#inst#autoinst_written(title, lnum) abort
  call s:written(matchstr(a:title, '^AutoInst: expand \zs[^ ,]\+'), a:lnum, 'AutoInst ', '')
endfunction

" The ports that the list of the instance of module from line lnum on names; v:null
" when there is no such list.
function! s:connected(module, lnum) abort
  let [l:out, l:in, l:depth, l:last] = [[], 0, 0, '']
  let [l:next, l:many] = [0, 8]
  for l:n in range(a:lnum, line('$'))
    if l:n < l:next
      continue
    elseif l:in == 2 && l:depth == 1
      " Most lines are one plain connection: they are read many at once.
      let l:plain = matchstrlist(getline(l:n, l:n + l:many - 1), '^\s*\.\zs\h\w*\ze\s*\%((\s*\w*\s*)\s*\)\=,\=\s*$')
      let l:run = indexof(l:plain, 'v:val.idx != v:key')
      let l:run = l:run < 0 ? len(l:plain) : l:run
      let l:many = l:run == l:many ? 2 * l:many : 8
      if l:run
        let l:out += map(l:plain[: l:run - 1], 'v:val.text')
        let [l:next, l:last] = [l:n + l:run, ',']
        continue
      endif
    endif
    for l:t in map(matchstrlist([getline(l:n)], s:token), 'v:val.text')
      if l:t =~# '^[([{]$'
        " (1: the parameters, 2: the list.)
        let l:in = l:in && !l:depth && l:t ==# '(' && l:last !=# '#' ? 2 : l:in
        let l:depth += 1
      elseif l:t =~# '^[])}]$'
        let l:depth -= 1
        if l:in == 2 && !l:depth
          return l:out
        endif
      elseif l:t ==# ';' && l:in
        return v:null
      elseif l:in == 2 && l:depth == 1 && l:last ==# '.'
        call add(l:out, substitute(l:t, '^\\', '', ''))
      elseif !l:in && substitute(l:t, '^\\', '', '') ==# a:module
        let [l:in, l:depth] = [1, 0]
      endif
      let l:last = l:t
    endfor
  endfor
  return v:null
endfunction

" Marks the module name of the instance written last, so that its line is found
" again after an edit above it.
function! s:tab_mark(lnum, col, len) abort
  if empty(prop_type_get('CavimInstTab'))
    call prop_type_add('CavimInstTab', {})
  endif
  call prop_remove({'type': 'CavimInstTab', 'all': 1})
  call prop_add(a:lnum, a:col, {'type': 'CavimInstTab', 'length': a:len})
endfunction

" `.clk_i (clk_i)` below line lnum becomes `.clk_i` where another instance of this
" module has that port so.
function! s:shorten(lnum) abort
  let l:top = search('\C^\s*\%(module\|endmodule\)\>', 'bnW')
  let l:end = search('\C^\s*endmodule\>', 'nW')
  " Once for all ports: a big module has thousands of lines, a big instance hundreds of ports.
  let l:short = {}
  " (Few lines have one; the short pattern finds them in a quarter of the time.)
  let l:lines = getline(max([l:top, 1]), l:end > 0 ? l:end : '$')
  for l:m in matchstrlist(map(matchstrlist(l:lines, '\%#=1\.\h\w*\s*\%([,)/]\|$\)'), 'l:lines[v:val.idx]'),
        \ '\C\%(^\s*\|[(,]\s*\)\.\zs\h\w*\ze\s*\%([,)]\|//\|$\)')
    let l:short[l:m.text] = 1
  endfor
  if empty(l:short)
    return
  endif
  for l:lnum in range(a:lnum + 1, line('$'))
    let l:m = matchlist(getline(l:lnum), '\C^\(\s*\.\(\h\w*\)\)\s*(\s*\2\s*)\(\s*,\=\)\s*$')
    if getline(l:lnum) =~# '^\s*)\s*;'
      return
    elseif !empty(l:m) && has_key(l:short, l:m[2])
      call setline(l:lnum, l:m[1] . l:m[3])
    endif
  endfor
endfunction

" An instance written on the blank line between others keeps one on either side.
function! s:keep_apart() abort
  let l:at = b:cavim_inst_tab
  let l:end = l:at.name_lnum
  while l:end < line('$') && getline(l:end) !~# '^\s*)\s*;'
    let l:end += 1
  endwhile
  if l:end < line('$') && getline(l:end + 1) =~# '\S' && getline(l:end + 1) !~# '\C^\s*\%(end\>\|`\)'
    call append(l:end, '')
  endif
  if l:at.lnum > 1 && getline(l:at.lnum - 1) =~# '\S' && getline(l:at.lnum - 1) !~# '^\s*\%(//\|`\)\|\*/\s*$' && !s:opens(getline(l:at.lnum - 1))
    call append(l:at.lnum - 1, '')
    call extend(l:at, {'lnum': l:at.lnum + 1, 'name_lnum': l:at.name_lnum + 1})
  endif
endfunction

" Whether the line ends with `begin` or `begin : label`.
function! s:opens(line) abort
  return substitute(a:line, '//.*\|/\*.\{-}\*/', '', 'g') =~# '\C\<begin\s*\%(:\s*\h\w*\s*\)\=$'
endfunction

" The indent of a new item between the lines prev and next (0: none).  Below a
" `begin` or the header of a module it is that of what follows, else one deeper, as
" :CvFormat does it.
function! s:item_indent(prev, next) abort
  let l:indent = matchstr(getline(a:prev), '^\s*')
  let l:body = getline(a:next) =~# '\C^\s*\%(\%(end\|endmodule\)\>\|`\)' || a:next == 0 ? v:null : matchstr(getline(a:next), '^\s*')
  let l:opens = s:opens(getline(a:prev))
  if !l:opens && !s:ends_header(a:prev)
    return l:indent
  elseif l:body isnot v:null && (!l:opens || strdisplaywidth(l:body) > strdisplaywidth(l:indent))
    return l:body
  endif
  let l:path = expand('%:p')
  let l:toml = !empty(cavim#eda#find_toml(l:path))
  let l:width = str2nr(cavim#toml#value(l:path, 'format', 'indent_size'))
  let l:level = cavim#toml#value(l:path, 'format', 'default_indent_level_inside_outmost_block')
  " A module's body: only where the project says how it indents.
  if !l:opens && (empty(l:level) ? !l:width : !str2nr(l:level))
    return l:indent
  endif
  return l:indent . (l:toml || &expandtab ? repeat(' ', l:width ? l:width : shiftwidth()) : "\t")
endfunction

" Whether the header of a module ends on the line: its first `;` that is not of an
" `import`.
function! s:ends_header(lnum) abort
  let l:view = winsaveview()
  call cursor(a:lnum, col([a:lnum, '$']))
  let l:top = search('\C^\s*\%(end\)\=module\>', 'bcnW')
  call winrestview(l:view)
  if !l:top || getline(l:top) !~# '\C^\s*module\>'
    return 0
  endif
  " Only up to what follows the header: a module has thousands of lines.
  let l:first = match(getline(l:top, a:lnum), ';')
  if l:first < 0
    return 0
  endif
  let [l:text, l:ended] = [join(map(getline(l:top, l:top + l:first - 1), 'substitute(v:val, "//.*", "", "")')), 0]
  for l:n in range(l:top + l:first, a:lnum)
    let l:line = substitute(getline(l:n), '//.*', '', '')
    if l:ended && l:line =~# '\S'
      return 0
    endif
    let l:text .= ' ' . l:line
    if !l:ended && l:line =~# ';'
      let l:text = substitute(l:text, '\C\<import\>[^;]*;', '', 'g')
      if l:text =~# ';\s*\S'
        return 0
      endif
      let l:ended = l:text =~# ';'
    endif
  endfor
  return l:ended
endfunction

" Whether synthesis leaves out what is written behind text: the last
" translate_off in it has no translate_on.
let s:switch = '\c\%(//\|/\*\).\{-}\<\%(translate_\|synthesis_\|rtl_synthesis\s\+\)\zso\%(n\|ff\)\>'
function! cavim#inst#left_out(text) abort
  let l:lines = filter(split(a:text, "\n"), 'v:val =~# s:switch')
  return !empty(l:lines) && matchstr(l:lines[-1], '^.*' . s:switch) ==? 'off'
endfunction

" Whether text has such a comment.
function! cavim#inst#switches(text) abort
  return a:text =~# s:switch
endfunction

" How the connections in lines are written, for a new one between them: the
" indent, the column of their `(` where they are aligned (width, else 0), the
" blanks at least in front of it (gap), whether blanks stand inside `( net )` (-1:
" no net there), and the one length `(net   )` is filled up to (span, else 0).
function! cavim#inst#binding_style(lines, default) abort
  let l:indent = v:null
  let [l:cols, l:gaps, l:inner] = [[], [], []]
  for l:line in a:lines
    " Several connections can stand on a line, the first behind the instance name.
    let l:whole = l:line =~# '^\s*\.[\\[:alpha:]_]'
    for l:part in split(l:whole ? l:line : substitute(l:line, '^.*(\s*\ze\.[\\[:alpha:]_]', '', ''), '\%()\|\w\)\s*,\s*\zs\ze\.[\\[:alpha:]_]')
      let l:m = matchlist(l:part, '\C^\(\s*\)\(\.\%(\h[[:alnum:]_$]*\|\\\S\+\s\)\)\%(\(\s*\)(\(.*\))\)\=\s*,\=\s*\%()\s*;\s*\)\=\%(\/[/*].*\)\=$')
      if empty(l:m)
        continue
      endif
      let l:indent = l:whole && l:indent is v:null ? l:m[1] : l:indent
      if l:part =~# '('
        call extend(l:cols, l:whole ? [strlen(l:m[2] . l:m[3])] : [])
        call add(l:gaps, strlen(l:m[3]))
        call extend(l:inner, l:m[4] =~# '\S' ? [l:m[4]] : [])
      endif
      let l:whole = 0
    endfor
  endfor
  let l:width = max(filter(uniq(sort(copy(l:cols), 'n')), 'count(l:cols, v:val) * 2 > len(l:cols)'))
  let l:blanks = empty(l:inner) ? -1 : len(filter(copy(l:inner), 'v:val =~# "^\\s.*\\s$"')) * 2 > len(l:inner)
  let l:spans = uniq(sort(map(copy(l:inner), 'strlen(v:val)'), 'n'))
  return {'indent': l:indent is v:null ? a:default : l:indent, 'gap': empty(l:gaps) ? 0 : min([min(l:gaps), 1]),
        \ 'width': max(l:gaps) > (len(l:cols) == 1) ? l:width : 0, 'blanks': l:blanks,
        \ 'span': len(l:inner) > 1 && len(l:spans) == 1 && match(l:inner, l:blanks > 0 ? '\S\s\s$' : '\S\s$') >= 0 ? l:spans[0] : 0}
endfunction

" `.port(net)` in that style; an open one stays `()`.  port: the server's name for it;
" net: as it is written.
function! cavim#inst#binding(port, net, style) abort
  let l:port = cavim#names#text(a:port)
  return '.' . l:port . repeat(' ', max([a:style.gap, a:style.width - strlen(l:port) - 1]))
        \ . '(' . cavim#inst#binding_net(a:net, a:style) . ')'
endfunction

function! cavim#inst#binding_net(net, style) abort
  if empty(a:net)
    return ''
  endif
  let l:side = a:style.blanks > 0 ? ' ' : ''
  let l:text = l:side . a:net . l:side
  return l:text . repeat(' ', a:style.span - strlen(l:text))
endfunction

" The fields <Tab> goes through in the instance written last: its name and what is
" in the parentheses of each `.port (net)` and `.PARAMETER(value)`, as [line, column,
" length].  The last one is the end of the instance, with length -1.  Empty when the
" cursor is not in that instance, or its first line is no longer where it was.
function! s:tab_fields() abort
  let l:at = get(b:, 'cavim_inst_tab', {})
  if !empty(l:at)
    " Lines put in or taken out above the instance move it.
    let l:mark = prop_find({'type': 'CavimInstTab', 'lnum': 1, 'col': 1}, 'f')
    let l:moved = get(l:mark, 'lnum', l:at.lnum) - l:at.lnum
    let l:at.lnum += l:moved
    let l:at.name_lnum += l:moved
  endif
  if empty(l:at) || getline(l:at.lnum) !~# '\C^\s*' . s:whole(l:at.module) || line('.') < l:at.lnum
    return []
  endif
  let l:fields = []
  for l:lnum in range(l:at.lnum, line('$'))
    let l:text = getline(l:lnum)
    if l:lnum > l:at.name_lnum && l:text =~# '^\s*)\s*;'
      call add(l:fields, [l:lnum, matchend(l:text, '^\s*)\s*;'), -1])
      return line('.') <= l:lnum ? l:fields : []
    elseif l:text =~# '^\s*\%(endmodule\|always\|assign\)\>'
      return []
    endif
    call extend(l:fields, map(s:nets(l:text), '[l:lnum] + v:val'))
    if l:lnum == l:at.name_lnum
      let [l:name, l:from, l:to] = matchstrpos(l:text, '\%(\h\w*\|\\\S\+\)\ze\s*(\s*$')
      call extend(l:fields, l:from >= 0 ? [[l:lnum, l:from + 1, l:to - l:from]] : [])
    endif
  endfor
  return []
endfunction

" [column, length] of what is in the parentheses of each `.name (...)` in text,
" with the blanks that pad it: a longer name does not get them behind it.  Of
" `( net  )` one blank on either side stays.
function! s:nets(text) abort
  let l:out = []
  let l:from = a:text =~# '^\s*//' ? -1 : matchend(a:text, '^.\{-}\.\%(\h\w*\|\\\S\+\s\)\s*(')
  while l:from >= 0
    let l:depth = 1
    let l:to = l:from
    while l:to < strlen(a:text)
      let l:string = a:text[l:to] ==# '"' ? matchend(a:text, '"\%(\\.\|[^"\\]\)*"', l:to) : -1
      let l:depth += (a:text[l:to] ==# '(') - (a:text[l:to] ==# ')')
      if !l:depth
        break
      endif
      let l:to = max([l:string, l:to + 1])
    endwhile
    if l:depth
      break
    endif
    let l:net = strpart(a:text, l:from, l:to - l:from)
    let l:side = l:net =~# '^\s.*\s$'
    call add(l:out, [l:from + 1 + l:side, strlen(l:net) - 2 * l:side])
    let l:from = matchend(a:text, '^\s*,\s*\.\%(\h\w*\|\\\S\+\s\)\s*(', l:to + 1)
  endwhile
  return l:out
endfunction

" The field after (1) or before (-1) the cursor; [] without one.
function! s:tab_target(direction) abort
  let l:fields = s:tab_fields()
  let [l:lnum, l:col] = [line('.'), col('.')]
  if a:direction < 0
    call reverse(filter(l:fields, 'v:val[0] < l:lnum || v:val[0] == l:lnum && v:val[1] + v:val[2] < l:col'))
  else
    call filter(l:fields, 'v:val[0] > l:lnum || v:val[0] == l:lnum && v:val[1] > l:col')
  endif
  return get(l:fields, 0, [])
endfunction

function! cavim#inst#jumpable(direction) abort
  return !empty(s:tab_target(a:direction))
endfunction

" <Tab>, <S-Tab> in Insert and Select mode: the next word replaces the field.
function! cavim#inst#jump(direction) abort
  let l:to = s:tab_target(a:direction)
  if empty(l:to)
    return
  endif
  let [l:lnum, l:col, l:len] = l:to
  if l:len < 0
    unlet! b:cavim_inst_tab
    call feedkeys("\<Esc>" . l:lnum . 'GA', 'ni')
  elseif l:len == 0
    call feedkeys("\<Esc>" . printf('%dG%d|zvi', l:lnum, virtcol([l:lnum, l:col])), 'ni')
  else
    call s:select(l:lnum, virtcol([l:lnum, l:col]), strchars(strpart(getline(l:lnum), l:col - 1, l:len)))
  endif
endfunction

" The a:len characters from screen column a:vcol on, in Select mode.
function! s:select(lnum, vcol, len) abort
  call feedkeys((mode() =~# '^[is\x13]' ? "\<Esc>" : '') . printf('%dG%d|zvv', a:lnum, a:vcol)
        \ . (a:len > 1 ? (a:len - 1) . 'l' : '') . "\<C-g>", 'ni')
endfunction

" An unfinished line above takes the new one as its rest: there is no instance
" then.  '' when all of the text down to line lnum parses.
function! s:broken_above(lnum) abort
  for l:diag in exists('*lsp#diag#GetDiagsForBuf') ? lsp#diag#GetDiagsForBuf(bufnr('%')) : []
    let l:lnum = l:diag.range.start.line + 1
    if get(l:diag, 'severity', 1) == 1 && l:lnum <= a:lnum
      return printf('the text above does not parse (%s, line %d), complete it first', l:diag.message,
            \ l:lnum < a:lnum ? l:lnum : prevnonblank(a:lnum - 1))
    endif
  endfor
  return ''
endfunction

" Why the project has no such module; '' when it has.
function! cavim#inst#absent(module) abort
  let l:res = cavim#lsp#execute('lazyverilog.moduleAbsent', [cavim#lsp#buffer_uri(), a:module])
  return l:res.ok && type(l:res.result) == v:t_dict ? get(l:res.result, 'reason', '') : ''
endfunction

" Waits until the server has read the project, a few seconds at most.  Before that it does
" not know where module stands, or knows only one of another project.  Returns whether it has.
function! cavim#inst#wait_read(module) abort
  let l:start = reltime()
  let l:n = 0
  while cavim#inst#absent(a:module) =~# 'still being indexed'
    if reltimefloat(reltime(l:start)) > 5
      return 0
    endif
    call cavim#lsp#pause(l:n, 100)
    let l:n += 1
  endwhile
  return 1
endfunction

" :cvinst <module> [instance]
function! cavim#inst#command(args) abort
  let l:a = split(a:args)
  if empty(l:a)
    let l:self = cavim#instpath#cursor_module()
    let l:names = filter(cavim#inst#modules(), 'v:val !=# l:self')
    let l:i = cavim#ui#select(l:names, 'Module to instantiate')
    if l:i < 0
      if empty(l:names)
        call cavim#ui#warn('No modules known yet: the project is still being read, or it has no filelist')
      endif
      return 0
    endif
    let l:a = [l:names[l:i]]
  endif
  let l:module = substitute(l:a[0], '^\\', '', '')
  let l:alone = '^\s*\%(' . s:whole(trim(cavim#names#text(l:module))) . '\)\=\s*$'
  let l:inst = len(l:a) > 1 ? l:a[1] : cavim#inst#default_name(l:module)
  " (With the cursor on `endmodule`: in front of it.)
  let l:lnum = cavim#inst#behind_item(max([1, line('.') - (getline('.') =~# '\C^\s*endmodule\>')]))
  if !cavim#preproc#can_insert(l:lnum + (getline(l:lnum) !~# l:alone))
    return 0
  endif
  let l:before = getline(l:lnum)
  " (The name of the module alone, typed before the command: that line.)
  if l:before !~# l:alone
    let l:before = v:null
    call append(l:lnum, s:item_indent(l:lnum, nextnonblank(l:lnum + 1)))
    let l:lnum += 1
  else
    call setline(l:lnum, s:item_indent(prevnonblank(l:lnum - 1), nextnonblank(l:lnum + 1)))
  endif
  return cavim#inst#expand(l:lnum, l:module, l:inst, l:before)
endfunction

" What hides the brackets and words in it, when it ends on its line.
let s:hidden = '//.*\|/\*.\{-}\*/\|"\%(\\.\|[^"\\]\)*"'
" The lines that need a look, found in one go: not those with nothing but closed
" pairs of brackets, one deep, and those with nothing but closed strings; both may
" have a `//` comment at the end.
let s:unbalanced = '\%#=1^\%([^()/"]*\%((\%([^()/"]*\%(([^()/"]*)\|"[^"\\]*"\)\)*[^()/"]*)[^()/"]*\)*\%(//.*\)\=$\)\@!.*'
let s:unclosed = '\%#=1^\%([^/"]*\%(\%("[^"\\]*\%(\\.[^"\\]*\)*"\|/\*[^*]*\*\+\%([^*/][^*]*\*\+\)*/\|/[^/*"]\)[^/"]*\)*\%(//.*\)\=$\)\@!'

" Line lnum, or the last one of the port list, the instance or the procedure
" that a new line below it would stand in.  (Not with searchpair() and synID():
" they take seconds at the end of a module of 5,000 lines.)
function! cavim#inst#behind_item(lnum) abort
  let l:lines = s:one_line_comments(getline(1, '$'))
  " A `)` at the very end of the line still counts as inside its brackets.
  let l:len = strlen(getline(a:lnum))
  let l:from = getline(a:lnum) =~# ')$' ? l:len - 1 : l:len
  let l:here = s:blank(l:lines[a:lnum - 1])
  let l:lines[a:lnum - 1] = strpart(l:here, 0, l:from)
  let l:open = len(s:still_open(l:lines[: a:lnum - 1], 0))
  let l:below = [repeat(' ', l:from) . strpart(l:here, l:from)] + l:lines[a:lnum :]
  if l:open > 0
    let [l:n, l:line, l:col] = s:closing(l:below, a:lnum, 0, l:open)
    if l:n > 0
      let l:view = winsaveview()
      call cursor(l:line, l:col + 1)
      let l:last = search(';', 'cnW')
      call winrestview(l:view)
      if l:last > 0
        return l:last
      endif
    endif
  endif
  " The outermost procedure: always, initial or final before its begin.
  let l:lines[a:lnum - 1] = l:here
  let l:begins = s:still_open(l:lines[: a:lnum - 1], 1)
  for l:i in range(len(l:begins))
    let [l:line, l:col] = l:begins[l:i]
    if strpart(getline(l:line), 0, l:col) =~# '\C\<\%(always\w*\|initial\|final\)\>'
      let l:want = len(l:begins) - l:i
      let l:end = s:closing(l:lines[a:lnum :], a:lnum + 1, 1, l:want)
      return l:end[0] == l:want ? l:end[1] : a:lnum
    endif
  endfor
  return a:lnum
endfunction

" The brackets, or with words the begin and end, of lines: [the numbers from 0 of the
" lines with some, what matchstrlist() finds in these (also what is hidden)].
function! s:pairs(lines, words) abort
  let l:at = s:lines_with(a:lines, a:words ? ['\C\<begin\>', '\C\<end\>'] : [s:unbalanced])
  return [l:at, matchstrlist(map(copy(l:at), 'a:lines[v:val]'),
        \ s:hidden . (a:words ? '\|\C\<\%(begin\|end\)\>' : '\|[()]'))]
endfunction

" The numbers from 0 of the lines with one of the patterns.  Also every long line when one
" is too long for the pattern (E363, from about 10,000 characters): slower, not wrong.
function! s:lines_with(lines, patterns) abort
  let l:at = []
  try
    for l:pattern in a:patterns
      let l:found = uniq(map(matchstrlist(a:lines, l:pattern), 'v:val.idx'))
      let l:at = empty(l:at) ? l:found : empty(l:found) ? l:at : uniq(sort(l:at + l:found, 'n'))
    endfor
  catch /^Vim\%((\a\+)\)\=:E363:/
    let [l:short, l:long] = s:long(a:lines)
    return empty(l:long) ? range(len(a:lines)) : uniq(sort(s:lines_with(l:short, a:patterns) + l:long, 'n'))
  endtry
  return l:at
endfunction

" [the lines with '' for each long one, the numbers of these].
function! s:long(lines) abort
  let l:long = map(matchstrlist(a:lines, '\%#=1^.\{1000}'), 'v:val.idx')
  let l:short = empty(l:long) ? a:lines : copy(a:lines)
  for l:n in l:long
    let l:short[l:n] = ''
  endfor
  return [l:short, l:long]
endfunction

" [[line, byte before it], ...]: the opening ones of s:pairs() that lines (from the
" first of the buffer) leave open, the outermost first.
function! s:still_open(lines, words) abort
  let [l:start, l:stop] = a:words ? ['begin', 'end'] : ['(', ')']
  let [l:at, l:pairs] = s:pairs(a:lines, a:words)
  let l:open = []
  for l:t in l:pairs
    if l:t.text ==# l:start
      call add(l:open, l:t)
    elseif l:t.text ==# l:stop && !empty(l:open)
      unlet l:open[-1]
    endif
  endfor
  return map(l:open, '[l:at[v:val.idx] + 1, v:val.byteidx]')
endfunction

" [how many, line, byte before the last]: where what is open above lines closes, up
" to number want; the first of lines has number lnum.
function! s:closing(lines, lnum, words, want) abort
  let [l:start, l:stop] = a:words ? ['begin', 'end'] : ['(', ')']
  let l:found = [0, 0, 0]
  let l:open = 0
  for l:i in range(0, len(a:lines) - 1, 500)
    let [l:at, l:pairs] = s:pairs(a:lines[l:i : l:i + 499], a:words)
    for l:t in l:pairs
      if l:t.text ==# l:start
        let l:open += 1
      elseif l:t.text !=# l:stop
        continue
      elseif l:open > 0
        let l:open -= 1
      else
        let l:found = [l:found[0] + 1, a:lnum + l:i + l:at[l:t.idx], l:t.byteidx]
        if l:found[0] == a:want
          return l:found
        endif
      endif
    endfor
  endfor
  return l:found
endfunction

" Line with blanks for what is hidden on it.
function! s:blank(line) abort
  return substitute(a:line, s:hidden, '\=repeat(" ", strlen(submatch(0)))', 'g')
endfunction

" The lines without the comments and strings that go on over several of them:
" blank there, every other character stays at its place.
function! s:one_line_comments(lines) abort
  let [l:short, l:long] = s:long(a:lines)
  let l:i = 0
  let l:some = s:lines_with(l:short, ['/\*', '"'])
  if len(l:some) < len(a:lines) / 4
    " Most often all of them end on their line.
    let l:k = match(map(copy(l:some), 'l:short[v:val]'), s:unclosed)
    if l:k < 0 && empty(l:long)
      return a:lines
    endif
    let l:i = l:k < 0 ? l:long[0] : empty(l:long) ? l:some[l:k] : min([l:some[l:k], l:long[0]])
  endif
  while 1
    let l:from = l:i
    let l:i = match(l:short, s:unclosed, l:from)
    while !empty(l:long) && l:long[0] < l:from
      call remove(l:long, 0)
    endwhile
    let l:i = !empty(l:long) && (l:i < 0 || l:long[0] < l:i) ? l:long[0] : l:i
    if l:i < 0
      break
    endif
    let l:line = a:lines[l:i]
    let l:at = match(s:blank(l:line), '/\*\|"')
    let l:quote = l:at >= 0 && l:line[l:at] ==# '"'
    if l:at >= 0
      let a:lines[l:i] = strpart(l:line, 0, l:at)
    endif
    if l:at < 0 || l:quote && l:line !~# '\\$'
      " A string without its end, as while it is typed: to the end of the line.
      let l:i += 1
      continue
    endif
    let l:end = l:quote ? '^\%(\\.\|[^"\\]\)*"' : '\*/'
    let l:to = match(a:lines, l:end, l:i + 1)
    for l:k in range(l:i + 1, (l:to < 0 ? len(a:lines) : l:to) - 1)
      let a:lines[l:k] = ''
    endfor
    if l:to < 0
      break
    endif
    " Another one may start behind the end.
    let l:at = matchend(a:lines[l:to], l:end)
    let a:lines[l:to] = repeat(' ', l:at) . strpart(a:lines[l:to], l:at)
    if l:short isnot a:lines && !empty(l:short[l:to])
      let l:short[l:to] = a:lines[l:to]
    endif
    let l:i = l:to
  endwhile
  return a:lines
endfunction

" What stands under `ifdef.  The server knows only the branches that are on, so the
" text tells it.  A place is a list of [macro, 1: defined, 0: not], which all have to
" be so; translate_off is like a macro.
let s:token = s:hidden . '\|\\[^[:space:]]\+\|`\=\h[[:alnum:]_$]*\|[][(){},;=.#]'
" The same with numbers and operators: they can be the argument of a macro, and they tell
" whether the value in front of a macro ends there.
let s:operator = '[-+*/%&|^~!<>?:]'
let s:value_token = s:token . '\|\d\w*\|''[sS]\=[bodhBODH]\w*\|' . s:operator
let s:conditional = '\%#=1\C`\%(ifn\=def\|elsif\|else\|endif\)\>'
" A macro that can bring a port or a condition of one.
let s:usage = '`\%(\%(timescale\|\%(end\)\=celldefine\|default_nettype\|resetall\|define\|undef\)\>\)\@!\h'
" A macro of the user.
let s:call = '\C`\%(\%(ifn\=def\|elsif\|else\|endif\|include\)\>\)\@!' . s:usage[1:]

" Takes a token into at: open has the conditions of the branches so far for each
" `ifdef, off is 1 in translate_off, want the directive whose macro comes next.
" Returns whether the token is about that, or a comment or a string.
function! s:conditions(at, token) abort
  if a:token =~# '^\%(//\|/\*\|"\)'
    let a:at.off = cavim#inst#switches(a:token) ? cavim#inst#left_out(a:token) : a:at.off
  elseif !empty(a:at.want)
    if a:at.want !=# '`elsif'
      call add(a:at.open, [])
    endif
    let a:at.open[-1] += [[a:token, a:at.want !=# '`ifndef']]
    let a:at.want = ''
  elseif a:token =~# '\C^`\%(ifn\=def\|elsif\)$' && (a:token !=# '`elsif' || !empty(a:at.open))
    let a:at.want = a:token
  elseif a:token ==# '`else' && !empty(a:at.open)
    let a:at.open[-1] += [[]]
  elseif a:token ==# '`endif' && !empty(a:at.open)
    call remove(a:at.open, -1)
  else
    return 0
  endif
  return 1
endfunction

function! s:place(at) abort
  let l:out = []
  for l:branches in a:at.open
    let l:out += map(filter(l:branches[: -2], '!empty(v:val)'), '[v:val[0], !v:val[1]]') + filter([l:branches[-1]], '!empty(v:val)')
  endfor
  return l:out + (a:at.off ? [['translate_off', 1]] : [])
endfunction

" The numbers of the lines that say where synthesis leaves something out.  (The two words
" first: s:switch takes 30 times as long.)
function! s:switching(lines) abort
  return filter(s:lines_with(a:lines, ['\ctranslate_o', '\csynthesis']), 'a:lines[v:val] =~# s:switch')
endfunction

" ── the place of a line ──────────────────────────────────────────────────
" A netlist has 100,000 lines with an `ifdef, and only what is open above a line counts for
" it.  A text: lines (without comments over several of them), some (the numbers of those
" with an `ifdef and the like), kinds (a character for each of these: i for `ifdef, e for
" `else and `elsif, n for `endif, s for a comment that says where synthesis leaves something
" out, x for all others), states (what s:to() had at some lines).
function! s:marked(lines) abort
  let l:switching = s:switching(a:lines)
  let l:some = s:lines_with(a:lines, [s:conditional])
  let l:some = empty(l:switching) ? l:some : uniq(sort(l:some + l:switching, 'n'))
  let l:kinds = map(copy(l:some), 'a:lines[v:val]')
  if !empty(l:switching)
    call map(l:kinds, 'v:val =~# s:switch ? "\x02" . v:val : v:val')
  endif
  if match(a:lines, '\\$') >= 0
    " (It may belong to a `define.)
    call map(l:kinds, 'l:some[v:key] > 0 && a:lines[l:some[v:key] - 1][-1 :] ==# "\\" ? "\x03" . v:val : v:val')
  endif
  let l:kinds = empty(l:kinds) ? '' : "\x01" . join(l:kinds, "\n\x01") . "\n"
  let l:end = '\s*\r\=\%(//[^\n]*\)\=\n'
  let l:other = '[^`"/\\\x02\x03\n]*'
  " (An `ifdef without its name takes what comes next.)
  let l:kinds = substitute(l:kinds, '\C`\%(ifn\=def\|elsif\)' . l:end . '\%x01\zs', "\x03", 'g')
  for [l:line, l:kind] in [['`ifn\=def\s\+\h[[:alnum:]_$]*' . l:end, 'i'], ['`endif' . l:end, 'n'],
        \ [l:other . '`ifn\=def\s\+\h[[:alnum:]_$]*\>' . l:other . '\%(`else\>' . l:other . '\)\=`endif\>' . l:other . l:end, ' '],
        \ ['`else' . l:end, 'e'], ['`elsif\s\+\h[[:alnum:]_$]*' . l:end, 'e'], ['//[^\n]*\n', ' '],
        \ ['\%x02\s*//[^\n]*\n', 's'], ['\%x02\s*/\*[^*\n]*\*/\s*\r\=\n', 's'], ['[^\n]*\n', 'x']]
    let l:kinds = substitute(l:kinds, '\C\%x01\s*' . l:line, l:kind, 'g')
  endfor
  return {'lines': a:lines, 'some': l:some, 'states': [],
        \ 'kinds': strlen(l:kinds) == len(l:some) ? l:kinds : repeat('x', len(l:some))}
endfunction

" How many of the numbers in list, which go up, are below n.
function! s:below(list, n) abort
  let [l:from, l:to] = [0, len(a:list)]
  while l:from < l:to
    let l:mid = (l:from + l:to) / 2
    if a:list[l:mid] < a:n
      let l:from = l:mid + 1
    else
      let l:to = l:mid
    endif
  endwhile
  return l:from
endfunction

" Takes line n into at, see s:conditions(), or what stands before its byte a:1.
function! s:take(at, lines, n, ...) abort
  if !s:of_define(a:lines, a:n)
    for l:m in matchstrlist([a:lines[a:n]], s:token . '\|\d\w*')
      if a:0 && l:m.byteidx >= a:1
        break
      endif
      call s:conditions(a:at, l:m.text)
    endfor
  endif
  let a:at.n = a:n + 1
endfunction

" Takes at from the start of line at.n to that of line n.  An `ifdef with its `endif in
" between changes nothing.
function! s:to(at, text, n) abort
  let l:from = a:at.n < a:n ? s:below(a:text.some, a:at.n) : 0
  let l:kinds = a:at.n < a:n ? strpart(a:text.kinds, l:from, s:below(a:text.some, a:n) - l:from) : ''
  let l:last = strridx(l:kinds, 's')
  let [l:kinds, l:was] = [tr(l:kinds, 's', ' '), '']
  while l:kinds !=# l:was
    let l:was = l:kinds
    let l:kinds = substitute(l:kinds, 'e\( *\)n', ' \1n', 'g')
    let l:kinds = substitute(l:kinds, 'i\( *\)n', ' \1 ', 'g')
  endwhile
  let l:kinds = l:last < 0 ? l:kinds : strpart(l:kinds, 0, l:last) . 's' . strpart(l:kinds, l:last + 1)
  let l:k = match(l:kinds, '[^ ]')
  while l:k >= 0 || !empty(a:at.want) && a:at.n < a:n
    " (The name can stand on the next line.)
    let l:line = empty(a:at.want) ? a:text.some[l:from + l:k] : a:at.n
    if l:line >= a:at.n
      call s:take(a:at, a:text.lines, l:line)
    endif
    let l:k = l:k >= 0 && a:text.some[l:from + l:k] < a:at.n ? match(l:kinds, '[^ ]', l:k + 1) : l:k
  endwhile
  let a:at.n = max([a:at.n, a:n])
endfunction

" Whether line n (from 0) belongs to a `define.
function! s:of_define(lines, n) abort
  let l:n = a:n
  while l:n > 0 && a:lines[l:n - 1] =~# '\\$'
    let l:n -= 1
  endwhile
  return a:lines[l:n] =~# '^\s*`define\>'
endfunction

" Whether nothing in lines can put a port under a condition: no `ifdef, `include or
" translate_off, and no other macro but in `[..]`.
function! s:plain(lines) abort
  " (In one string the characters are found six times as fast.)
  let l:text = tolower(join(a:lines, "\n"))
  let l:at = stridx(l:text, '`') < 0 ? -1 : match(a:lines, '\%#=1' . s:usage)
  while l:at >= 0
    if a:lines[l:at] =~# '\%#=1\%(^\|\]\)[^[]*' . s:usage
      return 0
    endif
    let l:at = match(a:lines, '\%#=1' . s:usage, l:at + 1)
  endwhile
  return stridx(l:text, 'translate_o') < 0 && stridx(l:text, 'synthesis') < 0 || empty(s:switching(a:lines))
endfunction

" A line with one port and its comma: [its direction, its name].  What is between them
" says nothing of the conditions, and most lines of a long list are such.
let s:range = '\[[^][`/"]*\]'
let s:one_port = '\C^\s*\(input\|output\|inout\)\>\%([[:alnum:]_$: \t]\|' . s:range . '\)*\%(\s\|' . s:range . '\)'
      \ . '\(\h[[:alnum:]_$]*\)\s*\%(' . s:range . '\s*\)*,\s*\%(//.*\)\=\r\=$'
" The same for many lines: with the comma behind the port and with it in front, the port
" with or without its direction (`module m (a, b); input a;`).
let s:a_port = '\%(\%(input\|output\|inout\)\>\%([[:alnum:]_$: \t]\|' . s:range . '\)*\%(\s\|' . s:range . '\)\)\='
      \ . '\(\h[[:alnum:]_$]*\)\s*\%(' . s:range . '\s*\)*'
let s:port_lines = ['\%#=1\C^\s*' . s:a_port . ',\s*\%(//.*\)\=\r\=$', '\%#=1\C^\s*,\s*' . s:a_port . '\%(//.*\)\=\r\=$']

" The ports of the lines of text from n on that have one each, [] when they are few.  first:
" whether the comma stands in front.
function! s:port_run(text, n, first) abort
  let l:end = get(a:text.some, s:below(a:text.some, a:n), len(a:text.lines))
  let [l:out, l:n, l:many] = [[], a:n, 32]
  while 1
    let l:found = l:n < l:end ? matchstrlist(a:text.lines[l:n : min([l:n + l:many, l:end]) - 1], s:port_lines[a:first], {'submatches': v:true}) : []
    let l:to = indexof(l:found, 'v:val.idx != v:key')
    let l:out += map(l:to < 0 ? l:found : l:to ? l:found[: l:to - 1] : [], 'v:val.submatches[0]')
    let l:n += l:many
    if len(l:out) < l:n - a:n
      return len(l:out) > 4 ? l:out : []
    endif
    let l:many = 2 * l:many
  endwhile
endfunction

let s:opens = '\C^\%(\%(macro\)\=module\|interface\)$'

" The headers of module in text (see s:marked()), one for each branch that has it (`ifdef A
" module m .. `else module m ..): [its place, [[token, place], ...], its line from 0, what
" s:body() returns]; and whether the last one has no end.  A token "\x01a b" stands for
" ports with a comma behind each.
function! s:headers(text, module) abort
  let l:at = {'open': [], 'off': 0, 'want': '', 'n': 0}
  let [l:out, l:in, l:place] = [[], 0, []]
  let [l:last, l:depth, l:import] = ['', 0, 0]
  let l:lines = a:text.lines
  let l:defines = match(l:lines, '`define\>') >= 0
  " Outside of a header only these lines count.  (Not `module` with another name behind it.)
  let l:some = s:lines_with(l:lines, ['\%#=1\C\<\%(\%(macro\)\=module\|interface\)\>' . (match(l:lines, '\C\<extern\>') >= 0 ? ''
        \ : '\%(\s\+\%(automatic\|static\|' . escape(a:module, '$\') . '\)\@!\h\)\@!')])
  let l:token = match(l:lines, '\%#=1' . s:call) < 0 ? s:token : s:value_token
  let [l:n, l:k, l:slow] = [-1, 0, 0]
  while 1
    let l:n += 1
    if !l:in && l:last !=# 'module' && empty(l:at.want)
      while l:k < len(l:some) && l:some[l:k] < l:n
        let l:k += 1
      endwhile
      let l:n = get(l:some, l:k, len(l:lines))
    endif
    if l:n >= len(l:lines)
      break
    elseif l:defines && s:of_define(l:lines, l:n)
      continue
    elseif l:at.n < l:n
      call s:to(l:at, a:text, l:n)
      let l:place = s:place(l:at)
    endif
    let l:at.n = l:n + 1
    if l:in && l:depth == 1 && l:n >= l:slow && empty(l:at.want)
      let l:first = l:lines[l:n] =~# '^\s*,'
      let l:run = l:first || l:out[-1][1][-1][0] =~# '^[,(]$' ? s:port_run(a:text, l:n, l:first) : []
      if !empty(l:run)
        let l:out[-1][1] += l:first ? [[',', l:place], ["\x01" . join(l:run[: -2]), l:place], [l:run[-1], l:place]]
              \ : [["\x01" . join(l:run), l:place], [',', l:place]]
        let l:n += len(l:run) - 1
        let l:at.n = l:n + 1
        continue
      endif
      let l:slow = l:n + 4
    endif
    let l:port = l:in && l:depth > 0 && empty(l:at.want) ? matchlist(l:lines[l:n], s:one_port)[1:2] : []
    if !empty(l:port) && l:lines[l:n] !~# s:switch
      let l:out[-1][1] += [[l:port[0], l:place], [l:port[1], l:place], [',', l:place]]
      continue
    endif
    for l:m in matchstrlist([l:lines[l:n]], l:token)
      let l:t = l:m.text
      if (l:t =~# '^[`/"]' || !empty(l:at.want)) && s:conditions(l:at, l:t)
        let l:place = s:place(l:at)
        if l:in && l:t[0] =~# '[`"]'
          call add(l:out[-1][1], [l:t[0] ==# '`' ? '`' : l:t, l:place])
        endif
      elseif l:in && l:t !~# '\C^\%(macro\)\=module$'
        call add(l:out[-1][1], [l:t, l:place])
        if l:t =~# '^[][(){};]$'
          let l:depth += (l:t =~# '^[([{]$') - (l:t =~# '^[])}]$')
          " (`import p::*;` can stand in front of the list.)
          let l:in = l:t !=# ';' || l:depth > 0 || l:import
          let l:import = l:import && l:t !=# ';'
          if !l:in && empty(filter(copy(l:out[-1][1]), 'v:val[0] ==# "#"'))
            let l:out[-1][3] = s:body(a:text, l:n, l:m.byteidx, l:at, l:out[-1][0])
          endif
        elseif l:t ==# 'import'
          let l:import = 1
        endif
      elseif l:last ==# 'module' && index(['automatic', 'static'], l:t) >= 0
        continue
      else
        if l:last ==# 'module' && l:t ==# a:module
          let [l:in, l:depth, l:import] = [1, 0, 0]
          call add(l:out, [l:place, [['', l:place]], l:n, [[], []]])
        elseif l:t =~# s:opens
          " (In a header: `ifdef A module m ( `else module m #(..) ( `endif has one list.)
          let l:in = 0
        endif
        let l:last = l:t !~# s:opens ? l:t : index(['extern', 'virtual'], l:last) >= 0 ? '' : 'module'
      endif
    endfor
  endwhile
  return [l:out, l:in]
endfunction

" The parameters of a module without `#(..)`, whose header ends in text at line n, byte col, with
" the state at and stands at place: [the tokens of its `parameter` declarations with their
" places, [[`include file in it, its place, its line], ...], n, where the macros stand that have
" such a declaration as an argument].  Not those of its functions, tasks and the like.
function! s:body(text, n, col, at, place) abort
  let [l:at, l:out, l:files] = [extend(deepcopy(a:at), {'n': a:n}), [], []]
  let [l:nest, l:in, l:skip, l:last, l:to] = [0, 0, 0, '', a:n - 1]
  if match(a:text.lines, '\Cparameter\>', a:n) < 0 && match(a:text.lines, '\C`include\>', a:n) < 0
    return [[], [], a:n, []]
  endif
  let l:uses = []
  let l:calls = match(a:text.lines, '\%#=1`\h[[:alnum:]_$]*\s*(', a:n) >= 0
  " (One pattern each: together they take many times as long in a large netlist.)
  let l:words = map(['parameter', '`include', 'module', 'function', 'task', 'class'], '"\\C" . v:val . "\\>"')
  while l:nest >= 0
    let l:from = l:to + 1
    let l:to = match(a:text.lines, '\C\<end\%(module\|interface\)\>', l:from)
    let l:lines = a:text.lines[l:from : l:to]
    let l:some = [0] + s:lines_with(l:lines, l:words)
    let [l:i, l:k] = [-1, 0]
    while 1
      let l:i += 1
      if !l:in && !l:skip && empty(l:at.want)
        while l:k < len(l:some) && l:some[l:k] < l:i
          let l:k += 1
        endwhile
        let l:i = get(l:some, l:k, len(l:lines))
      endif
      if l:i >= len(l:lines)
        break
      elseif s:of_define(l:lines, l:i)
        continue
      endif
      call s:to(l:at, a:text, l:from + l:i)
      let l:at.n = l:from + l:i + 1
      for l:m in matchstrlist([l:lines[l:i]], s:value_token)
        let l:t = l:m.text
        if l:from + l:i == a:n && l:m.byteidx <= a:col
          continue
        elseif s:conditions(l:at, l:t)
          if l:t[0] ==# '"' && l:last ==# '`include' && !l:nest
            call add(l:files, [l:t[1:-2], s:place(l:at), l:from + l:i])
          endif
        elseif l:skip
          " (The header of the module in another branch, which has this body, too.)
          let l:skip = l:t !=# ';'
        elseif l:in
          call add(l:out, [l:t, s:place(l:at)])
          let l:in = l:t !=# ';'
        elseif l:t ==# 'parameter' && !l:nest
          let l:by = l:calls ? s:caller(l:lines, l:i, l:m.byteidx) : []
          let l:in = empty(l:by)
          let l:uses += l:in ? [] : [[l:from + l:by[0], l:by[1]]]
        elseif l:t =~# '\C^\%(module\|function\|task\|class\)$'
          if l:t ==# 'module' && s:apart(a:place, s:place(l:at))
            let l:skip = 1
          elseif strpart(l:lines[l:i], 0, l:m.byteidx) !~# '\C\<\%(import\|export\|extern\|pure\|typedef\)\>'
            let l:nest += 1
          endif
        elseif l:t =~# '\C^end\%(module\|function\|task\|class\)$'
          let l:nest -= 1
        endif
        let l:last = l:t
      endfor
    endwhile
    if l:to < 0
      break
    endif
  endwhile
  return [l:out, l:files, a:n, l:uses]
endfunction

" [line, byte] of the macro in whose arguments byte col of line n of lines stands; [] for none.
function! s:caller(lines, n, col) abort
  let l:depth = 0
  for l:k in range(a:n, max([0, a:n - 30]), -1)
    let l:line = s:blank(l:k == a:n ? strpart(a:lines[l:k], 0, a:col) : a:lines[l:k])
    for l:m in reverse(matchstrlist([l:line], '\%(`\h[[:alnum:]_$]*\s*\)\=[()]'))
      if l:m.text[-1:] ==# ')'
        let l:depth += 1
      elseif l:depth
        let l:depth -= 1
      elseif l:m.text[0] ==# '`'
        return [l:k, l:m.byteidx]
      endif
    endfor
  endfor
  return []
endfunction

" For cavim#inst#place_at(): what stands under a condition in lines.
function! cavim#inst#places(lines) abort
  return match(a:lines, s:conditional) < 0 && empty(s:switching(a:lines)) ? [] : s:marked(s:one_line_comments(copy(a:lines)))
endfunction

" The place of byte col in line lnum, both from 0.
function! cavim#inst#place_at(places, lnum, col) abort
  if empty(a:places) || empty(a:places.some)
    return []
  endif
  let l:n = min([a:lnum, len(a:places.lines)])
  let l:k = s:below(map(copy(a:places.states), 'v:val.n'), l:n)
  try
    if get(get(a:places.states, l:k, {}), 'n', -1) != l:n
      let l:state = l:k ? deepcopy(a:places.states[l:k - 1]) : {'open': [], 'off': 0, 'want': '', 'n': 0}
      call s:to(l:state, a:places, l:n)
      call insert(a:places.states, l:state, l:k)
    endif
    let l:state = a:places.states[l:k]
    if a:col > 0 && l:n < len(a:places.lines) && (!empty(l:state.want) || a:places.lines[l:n] =~# s:conditional . '\|/')
      let l:state = deepcopy(l:state)
      call s:take(l:state, a:places.lines, l:n, a:col)
    endif
  catch /^Vim\%((\a\+)\)\=:E363:/
    " A line too long for the pattern.
    return []
  endtry
  return s:place(l:state)
endfunction

" Whether two places are in different branches.
function! s:apart(one, other) abort
  return !empty(filter(copy(a:one), {_, c -> index(a:other, [c[0], !c[1]]) >= 0}))
endfunction

" One item of a port list, without what is in brackets: its name goes to ports of
" header, or to brought when a macro or an `include brings it.
function! s:header_item(header, item) abort
  let [l:name, l:value, l:others] = [[''], 0, []]
  for l:one in a:item
    let l:t = l:one[0]
    if l:t ==# '=' || l:t ==# '.' && empty(l:name[0])
      let l:value = l:t ==# '=' ? 1 : 2
    elseif l:t =~# '^[\\[:alpha:]_]'
      " The last port of a branch may have no comma: `ifdef A input a `else input b `endif
      " (and not `ifdef A input `else output `endif c).
      if !empty(l:name[0]) && s:apart(l:name[1], l:one[1])
        call add(l:others, l:name)
        let l:value = 0
      elseif l:value != 1
        call filter(l:others, {_, other -> s:apart(other[1], l:one[1])})
      endif
      let [l:name, l:value] = l:value == 1 ? [l:name, 1] : [l:one, l:value == 2]
    endif
  endfor
  for l:one in l:others + (empty(l:name[0]) ? [] : [l:name])
    " (The server has \a[0] without the backslash, too.)
    let l:name = substitute(l:one[0], '^\\', '', '')
    if !has_key(a:header.ports, l:name) && !has_key(a:header.brought, l:name)
      call add(a:header.names, l:name)
    endif
    let l:to = len(l:one) > 2 ? a:header.brought : a:header.ports
    let l:to[l:name] = get(l:to, l:name, []) + [l:one[1]]
  endfor
endfunction

" ── what a macro or an `include brings to a list ─────────────────────────
" in: {'file', 'lines', 'places' (see s:marked()), 'set' (the macros it defines), 'includes',
" 'line' (of the module, from 0), 'defines' (the numbers of the lines that s:defines() reads),
" 'all' (all lines of the file when lines has not)}, and what has been read for it.

function! s:text(file) abort
  let l:bnr = cavim#lsp#file_bufnr(a:file)
  return bufloaded(l:bnr) ? getbufline(l:bnr, 1, '$') : cavim#lsp#file_lines(a:file)
endfunction

" A file as s:defines() and s:expanded() need it.
function! s:read(in, file) abort
  if !has_key(a:in.read, a:file)
    let l:lines = s:one_line_comments(copy(s:text(a:file)))
    let a:in.read[a:file] = {'lines': l:lines, 'places': s:marked(l:lines), 'set': s:set(l:lines), 'includes': s:includes(l:lines)}
  endif
  return a:in.read[a:file]
endfunction

" The macros that lines define or take away.
function! s:set(lines) abort
  return map(matchstrlist(a:lines, '\%#=1\C`\%(define\|undef\)\s\+\zs\h[[:alnum:]_$]*'), 'v:val.text')
endfunction

" [[line from 0, file], ...] for each `include in lines.
function! s:includes(lines) abort
  return map(matchstrlist(a:lines, '\C^\s*`include\s\+"[^"]*'), '[v:val.idx, matchstr(v:val.text, "[^\"]*$")]')
endfunction

" A place in a file without `ifndef FILE_SVH, which the file itself defines.
function! s:unguarded(place, set) abort
  return empty(a:place) ? a:place : filter(copy(a:place), 'v:val[1] || index(a:set, v:val[0]) < 0')
endfunction

" The files of the project and the directories of its `include files.
function! s:project(in) abort
  if !has_key(a:in, 'project')
    try
      let l:p = cavim#eda#project(a:in.file)
      let l:read = has_key(l:p, 'error') ? {} : cavim#eda#project_files(l:p)
    catch /^Vim\%((\a\+)\)\=:E/
      let l:read = {}
    endtry
    let l:dirs = map(get(l:read, 'dirs', []), 'substitute(v:val, "/*$", "", "")')
    let l:files = keys(get(l:read, 'files', {}))
    " (Without a filelist the directory of the module.)
    let l:which = 'v:val =~? "\\.\\%(s\\=vh\\|h\\|inc' . (empty(l:files) ? '\\|s\\=v' : '') . '\\)$"'
    for l:dir in uniq(sort(l:dirs + [fnamemodify(a:in.file, ':h')]))
      let l:files += map(isdirectory(l:dir) ? readdir(l:dir, l:which, {'sort': 'none'}) : [], 'l:dir . "/" . v:val')
    endfor
    let a:in.project = {'dirs': l:dirs, 'files': uniq(sort(l:files))}
  endif
  return a:in.project
endfunction

" The path of an `include file; '' for none.
function! s:included(in, name) abort
  if !has_key(a:in.paths, a:name)
    let a:in.paths[a:name] = s:find(a:in, a:name)
  endif
  return a:in.paths[a:name]
endfunction

function! s:find(in, name) abort
  for l:Dirs in a:name =~# '^/' ? [{-> ['']}] : [{-> a:in.dirs}, {-> s:project(a:in).dirs}]
    for l:dir in l:Dirs()
      let l:path = empty(l:dir) ? a:name : simplify(l:dir . '/' . a:name)
      if filereadable(l:path)
        let l:dir = fnamemodify(l:path, ':h')
        call extend(a:in.dirs, index(a:in.dirs, l:dir) < 0 ? [l:dir] : [])
        return l:path
      endif
    endfor
  endfor
  return get(filter(copy(s:project(a:in).files), 'v:val[-strlen(a:name) - 1 :] ==# "/" . a:name'), 0, '')
endfunction

" The files that the file of the module includes, and those that they include.
function! s:near(in) abort
  if !has_key(a:in, 'near')
    let [a:in.near, l:todo] = [[], [a:in.includes]]
    while !empty(l:todo)
      for [l:line, l:name] in remove(l:todo, 0)
        let l:path = s:included(a:in, l:name)
        if !empty(l:path) && index(a:in.near, l:path) < 0
          call add(a:in.near, l:path)
          call add(l:todo, s:read(a:in, l:path).includes)
        endif
      endfor
    endwhile
  endif
  return a:in.near
endfunction

" The other files that define macro name.
function! s:far(in, name) abort
  if !has_key(a:in, 'far')
    let a:in.far = {}
    for l:file in s:project(a:in).files
      let l:bnr = cavim#lsp#file_bufnr(l:file)
      let l:lines = bufloaded(l:bnr) ? getbufline(l:bnr, 1, '$') : filereadable(l:file) ? readfile(l:file) : []
      for l:m in matchstrlist(l:lines, '\C^\s*`define\s\+\h[[:alnum:]_$]*')
        let l:macro = matchstr(l:m.text, '\S*$')
        let a:in.far[l:macro] = get(a:in.far, l:macro, []) + [l:file]
      endfor
    endfor
  endif
  return uniq(get(a:in.far, a:name, []))
endfunction

" The places in list without where place holds, too: `ifdef B without `ifdef A is
" `ifdef B `ifndef A.  With more than one condition in place each one makes a place of its own.
" That can go on for ever, and nobody reads it: from s:most conditions on it is one place with
" one condition, "a condition in `NAME" of the macro name, which nothing settles.
let s:most = 16
function! s:without(list, place, name) abort
  let l:vague = ['`' . a:name, 1]
  let l:out = []
  for l:one in a:list
    let l:more = filter(copy(a:place), 'index(l:one, v:val) < 0')
    " (Nothing says `translate_on`.)
    if s:apart(l:one, a:place) || index(l:one, l:vague) >= 0 && !empty(l:more) || match(map(copy(l:more), 'v:val[0]'), '^translate_off$') >= 0
      call add(l:out, l:one)
      continue
    endif
    let l:out += index(l:more, l:vague) >= 0 ? [[l:vague]]
          \ : map(copy(l:more), {i, c -> l:one + (i ? l:more[: i - 1] : []) + [[c[0], !c[1]]]})
  endfor
  return l:out ==# a:list || len(flattennew(l:out, 1)) <= s:most ? l:out : [[l:vague]]
endfunction

" The places in list without others.  (`ifdef name of a macro that stands in none of the files
" says nothing.)
function! s:left(list, others, name) abort
  let l:out = a:list
  for l:one in a:others
    let l:out = index(l:one, [a:name, 1]) < 0 ? s:without(l:out, l:one, a:name) : l:out
  endfor
  return l:out
endfunction

" Takes the `define lines of macro name in text above line `line` that count into to.texts:
" [[parameters, lines of its text, its places, whether it is only for `ifndef name], ...].
" An `include between them counts at its line, with its place.  a:1: the place of text
" itself, a:2: how deep it is included, a:3: whether it has been read before.  to: also set
" (the macros of the files with such a line) and seen (the files).
function! s:defines(in, text, name, line, to, ...) abort
  let [l:around, l:level, l:again] = a:0 ? a:000 : [[], 0, 0]
  let l:some = index(a:text.set, a:name) < 0 ? [] : map(matchstrlist(a:text.lines,
        \ '\C^\s*`\%(define\|undef\)\s\+' . escape(a:name, '$') . '[[:alnum:]_$]\@!'), '[v:val.idx, "", v:val.text]')
  if empty(l:some) && empty(a:text.includes)
    return
  endif
  let l:some = filter(sort(l:some + map(copy(a:text.includes), 'v:val + [""]'), {a, b -> a[0] - b[0]}), 'v:val[0] < a:line')
  let l:places = map(copy(l:some), 'cavim#inst#place_at(a:text.places, v:val[0], 0)')
  " What stands above one for all does not count.
  let l:n = len(l:some) - 1
  while l:n > 0 && (empty(l:some[l:n][2]) || !empty(s:unguarded(l:places[l:n], a:text.set)) || index(l:places[l:n], [a:name, 0]) >= 0)
    let l:n -= 1
  endwhile
  for l:n in range(max([l:n, 0]), len(l:some) - 1)
    let [l:line, l:file, l:found] = l:some[l:n]
    let l:own = s:unguarded(l:places[l:n], a:text.set)
    let l:guarded = l:own !=# l:places[l:n]
    " (Behind `ifndef FILE_SVH there is nothing more the second time.)
    if l:again && l:guarded && index(l:places[l:n], [a:name, 0]) < 0
      continue
    elseif empty(l:found)
      let l:path = l:level > 8 ? '' : s:included(a:in, l:file)
      if !empty(l:path)
        let [l:text, l:before] = [s:read(a:in, l:path), get(a:to.seen, l:path, 0)]
        let a:to.seen[l:path] = 1
        call s:defines(a:in, l:text, a:name, len(l:text.lines), a:to, l:around + l:own, l:level + 1, l:before)
      endif
      continue
    endif
    let a:to.set += l:level ? a:text.set : []
    let l:place = l:around + l:own
    let l:default = index(l:places[l:n], [a:name, 0]) >= 0
    " This one counts from here on, where it is there; the one of `ifndef name where none is.
    let l:there = [l:place]
    if l:default
      let l:there = s:left(l:there, flattennew(map(copy(a:to.texts), 'v:val[2]'), 1), a:name)
    else
      let l:now = filter(copy(l:place), 'v:val !=# [a:name, 1]')
      if l:now !=# l:place && !empty(a:to.texts)
        " (`ifdef name: where one is.)
        let l:there = map(filter(flattennew(map(copy(a:to.texts), 'v:val[2]'), 1), '!s:apart(v:val, l:now)'),
              \ {_, one -> one + filter(copy(l:now), {_, c -> index(one, c) < 0})})
      endif
      " (An `include file with a guard may have been read before, for another file: it does not
      " take away for good what others have.)
      if !l:level || !l:guarded || !empty(l:now)
        call filter(map(a:to.texts, {_, one -> [one[0], one[1], s:without(one[2], l:now, a:name), one[3]]}), '!empty(v:val[2])')
      endif
    endif
    if l:found !~# '`define'
      continue
    endif
    let l:body = [strpart(a:text.lines[l:line], strlen(l:found))]
    while l:body[-1] =~# '\\\s*$' && l:line + 1 < len(a:text.lines)
      let l:line += 1
      let l:body[-1] = substitute(l:body[-1], '\\\s*$', '', '')
      call add(l:body, a:text.lines[l:line])
    endwhile
    let l:params = []
    if l:body[0] =~# '^('
      while l:body[0] !~# ')' && len(l:body) > 1
        let l:body = [l:body[0] . l:body[1]] + l:body[2:]
      endwhile
      let l:params = map(split(matchstr(l:body[0], '^(\zs[^)]*'), ','), 'matchlist(v:val, "^\\s*\\(\\h[[:alnum:]_$]*\\)\\s*=\\=\\s*\\(.*\\)")[1:2]')
      let l:body[0] = matchstr(l:body[0], ')\zs.*')
    endif
    call filter(l:params, '!empty(v:val)')
    let a:to.texts += empty(l:there) ? [] : [[l:params, l:body, l:there, l:default]]
  endfor
endfunction

" The texts of macro name, see s:defines(), with one place each: from the file of the module
" and what it includes above the module, else from its other `include files, else, with far,
" from any file of the project.  Behind one that is only for `ifndef name the others count,
" too; it counts where those of an `include are not.
function! s:macro(in, to, name, far) abort
  " (The lines between two `define say the same.)
  let l:key = join([a:name, s:below(a:in.defines, a:in.line), !empty(a:far)])
  if !has_key(a:in.texts, l:key)
    let l:to = {'texts': [], 'set': [], 'seen': {}}
    call s:defines(a:in, a:in, a:name, a:in.line, l:to)
    let l:Flat = {one -> map(copy(one[2]), '[one[0], one[1], v:val, one[3]]')}
    let [l:out, l:near] = [flattennew(map(l:to.texts, 'l:Flat(v:val)'), 1), 1]
    for l:Files in [function('s:near', [a:in])] + (a:far ? [function('s:far', [a:in, a:name])] : [])
      if !empty(filter(copy(l:out), '!v:val[3]'))
        break
      endif
      for l:file in filter(copy(l:Files()), '!has_key(l:to.seen, v:val)')
        let l:one = {'texts': [], 'set': [], 'seen': {l:file : 1}}
        let l:text = s:read(a:in, l:file)
        call s:defines(a:in, l:text, a:name, len(l:text.lines), l:one)
        let l:to.set += empty(l:one.texts) ? [] : l:text.set + l:one.set
        let l:out += flattennew(map(l:one.texts, 'l:Flat(v:val)'), 1)
        call extend(l:to.seen, l:one.seen)
      endfor
      let l:others = l:near ? filter(copy(l:out), '!v:val[3] && !empty(v:val[2])') : []
      for l:one in empty(l:others) ? [] : filter(copy(l:out), 'v:val[3]')
        " (Nowhere: their order may be another one.)
        let l:places = s:left([l:one[2]], map(copy(l:others), 'v:val[2]'), a:name)
        call remove(l:out, index(l:out, l:one))
        let l:out += map(empty(l:places) ? [l:one[2]] : l:places, '[l:one[0], l:one[1], v:val, 1]')
      endfor
      let l:near = 0
    endfor
    let a:in.texts[l:key] = [l:out, uniq(sort(l:to.set))]
  endif
  let [l:out, l:set] = a:in.texts[l:key]
  let a:to.set += l:set
  return l:out
endfunction

" Whether a text of macro name, or a macro that it calls, has something: with what ==# ',' a
" comma or a `;` outside of brackets, as what brings items behind others has (or, with far, one
" whose text is not found), else that word.
function! s:has(in, to, name, what, far, seen) abort
  if has_key(a:seen, a:name)
    return 0
  endif
  let a:seen[a:name] = 1
  let l:calls = []
  let l:texts = s:macro(a:in, a:to, a:name, a:far)
  if empty(l:texts) && a:what ==# ',' && a:far
    return 1
  endif
  for l:one in l:texts
    let l:depth = 0
    for l:m in matchstrlist(l:one[1], s:value_token)
      let l:t = l:m.text
      let l:depth += (l:t =~# '^[([{]$') - (l:t =~# '^[])}]$')
      if a:what ==# ',' ? !l:depth && l:t =~# '^[,;]$' : l:t ==# a:what
        return 1
      elseif l:t =~# '^`.' && l:t =~# s:call && !(l:depth && a:what ==# ',')
        call add(l:calls, l:t[1:])
      endif
    endfor
  endfor
  return !empty(filter(uniq(l:calls), 's:has(a:in, a:to, v:val, a:what, a:far, a:seen)'))
endfunction

" The tokens of lines, which stand at place; by: what brings them.
function! s:tokens(lines, place, set, by) abort
  let [l:at, l:out, l:here] = [{'open': [], 'off': 0, 'want': ''}, [], a:place]
  for l:m in matchstrlist(a:lines, s:value_token)
    let l:t = l:m.text
    if (l:t =~# '^[`/"]' || !empty(l:at.want)) && s:conditions(l:at, l:t)
      let l:here = a:place + s:unguarded(s:place(l:at), a:set)
      let l:out += l:t[0] ==# '`' ? [['`', l:here, a:by]] : l:t[0] ==# '"' ? [[l:t, l:here, a:by]] : []
    else
      " (Behind a `;` comes the next declaration.)
      call add(l:out, [l:t ==# ';' ? ',' : l:t, l:here, a:by])
    endif
  endfor
  return l:out
endfunction

" The arguments of a macro from the tokens behind it, which are taken from todo (the
" next one is the last).
function! s:arguments(todo) abort
  let [l:out, l:depth] = [[''], 0]
  while !empty(a:todo)
    let l:t = remove(a:todo, -1)[0]
    let l:depth += (l:t =~# '^[([{]$') - (l:t =~# '^[])}]$')
    if !l:depth
      break
    elseif l:depth == 1 && l:t ==# ','
      call add(l:out, '')
    elseif l:depth > 1 || l:t !=# '('
      let l:out[-1] .= (l:out[-1] =~# '\w$' ? ' ' : '') . l:t
    endif
  endwhile
  return l:out
endfunction

" The tokens of a list with the text of the macros and `include files that bring items of
" it in place of them.  One whose text is not found goes to made of to, with its place.
function! s:expanded(in, to, tokens) abort
  let [l:out, l:todo] = [[], reverse(copy(a:tokens))]
  " (last: the last word of the item; value: behind its `=`; before: the token before.)
  let [l:depth, l:last, l:value, l:before] = [0, '', 0, '']
  while !empty(l:todo)
    let l:one = remove(l:todo, -1)
    let l:t = l:one[0]
    let l:file = l:t ==# '`include'
    " In `= 1 + `W` the macro belongs to the value, unless it brings more items behind it;
    " in `= 1 `PORTS` it stands behind the value.
    if l:t !~# '^`.' || l:depth || l:value && !l:file && l:before =~# '^\%(=\|' . s:operator . '\|''[sS]\=[bodhBODH]\)$'
          \ && !s:has(a:in, a:to, l:t[1:], ',', 0, {})
      let l:depth += (l:t =~# '^[([{]$') - (l:t =~# '^[])}]$')
      if !l:depth && l:t =~# '^\%([,=]$\|[\\[:alpha:]_]\)'
        let l:value = l:t ==# '=' || l:value && l:t !=# ','
        let l:last = l:t ==# ',' ? '' : l:t ==# '=' ? l:last : l:t
      endif
      let l:before = l:depth || l:t ==# '`' ? l:before : l:t
      call add(l:out, l:one)
      continue
    endif
    let [l:by, l:level, l:new] = [get(l:one, 2, l:t), get(l:one, 3, 0) + 1, []]
    if l:file
      let l:name = !empty(l:todo) && l:todo[-1][0] =~# '^"' ? remove(l:todo, -1)[0][1:-2] : ''
      let l:by = l:by ==# l:t ? l:t . ' "' . l:name . '"' : l:by
      let l:path = empty(l:name) || l:level > 8 ? '' : s:included(a:in, l:name)
      let [l:found, l:sure] = [!empty(l:path), 1]
      if l:found
        let l:text = s:read(a:in, l:path)
        let a:to.set += l:text.set
        let l:new = s:tokens(filter(copy(l:text.lines), '!s:of_define(l:text.lines, v:key)'), l:one[1], l:text.set, l:by)
      endif
    else
      " Not the type in `BYTE [3:0] data_i.  `PORTS(a) brings some, `NAME(a) behind `input
      " logic` its name; behind a name it can be `, input b`, or `[3:0]`.
      let l:behind = s:behind(l:todo)
      let l:sure = empty(l:last) ? l:behind != 1 : !l:behind
      let l:texts = l:level > 8 ? [] : s:macro(a:in, a:to, l:t[1:], l:sure)
      let l:found = !empty(l:texts)
      " Behind a value it can be another word of it, unless nobody knows its text.
      if (!l:sure || l:value) && (l:found || !l:sure) && !s:has(a:in, a:to, l:t[1:], ',', l:sure, {})
        call add(l:out, l:one)
        let l:before = l:t
        continue
      endif
      let l:sure = l:value || empty(l:last) || l:last =~# s:kind
      let l:args = !empty(l:todo) && l:todo[-1][0] ==# '(' && (!l:found || !empty(l:texts[0][0])) ? s:arguments(l:todo) : []
      for [l:params, l:body, l:place, l:default] in l:texts
        let l:values = {}
        for l:i in range(len(l:params))
          let l:values[l:params[l:i][0]] = empty(get(l:args, l:i, '')) ? l:params[l:i][1] : l:args[l:i]
        endfor
        let l:new += s:tokens(map(copy(l:body), {_, line -> substitute(substitute(line, '\h[[:alnum:]_$]*',
              \ {m -> get(l:values, m[0], m[0])}, 'g'), '``', '', 'g')}), l:one[1] + l:place, [], l:by)
      endfor
    endif
    if l:found
      let l:todo += reverse(map(l:new, 'v:val[:2] + [l:level]'))
    elseif l:sure
      call add(a:to.made, [l:one[1], l:by])
    endif
    if empty(a:to.by) && (empty(l:new) ? !l:found && l:sure : 1)
      let a:to.by = l:by
    endif
  endwhile
  return l:out
endfunction

" The words that a name follows.
let s:kind = '\C^\%(parameter\|input\|output\|inout\|ref\|logic\|wire\|reg\|tri\|bit\|byte\|int\|integer\|type\|var\|signed\|unsigned\)$'

" How many words an item of a list still has in todo, up to its `=`.
function! s:behind(todo) abort
  let [l:n, l:words, l:depth] = [len(a:todo) - 1, 0, 0]
  while l:n >= 0
    let l:t = a:todo[l:n][0]
    let l:depth += (l:t =~# '^[([{]$') - (l:t =~# '^[])}]$')
    if l:depth < 0 || !l:depth && l:t =~# '^[,=]$'
      break
    endif
    let l:words += !l:depth && l:t =~# '^[\\[:alpha:]_]'
    let l:n -= 1
  endwhile
  return l:words
endfunction

" The ports of module as its text has them, in every branch: names, ports {name: [its
" places]}, brought (the same for those of a macro or an `include), made ([[place, what],
" ...]: a macro or an `include that brings ports, but its text is not found), by (the first
" one that brings some), params (the same for the parameters), files (the `include files in
" the body: s:brings()), bodies (of the parameters: what s:more() has to read), around (the
" places of the module), set (the macros that the files define themselves: AutoInst does not
" write those), own (those of the module's file), fixed (those that it always defines), now
" (what it has now), under (what cavim#inst#under() found).  Of several modules with that
" name (another project in this Vim, a stub) the nearest one to this buffer that has the
" ports in a:known (or what it returns), or gets some from a macro or an `include.  a:1: the parameters it has
" now, a:2: its files. {}: there is none, or its text has no condition.  No names: the text could not be
" read. (Of `module m (a, b);` the list counts: what it does not name is no port, whatever
" is declared below.)
function! cavim#inst#header(module, known, ...) abort
  let l:here = split(cavim#lsp#fname_from_uri(cavim#lsp#buffer_uri()), '/')
  let l:files = a:0 > 1 ? copy(a:2) : s:files_of(a:module)
  " (The bytes do for this: a large netlist is ready at once.)
  if empty(filter(copy(l:files), {_, file -> !s:plain(bufloaded(cavim#lsp#file_bufnr(file)) ? s:text(file)
        \ : filereadable(file) ? readfile(file, 'b') : [])}))
    return {}
  endif
  let l:now = [type(a:known) == v:t_func ? a:known() : a:known, get(a:000, 0, [])]
  let l:best = s:header('', [], a:module, l:now)
  for l:file in sort(l:files, {a, b -> s:shared(split(b, '/'), l:here) - s:shared(split(a, '/'), l:here)})
    try
      let l:header = s:header(l:file, s:text(l:file), a:module, l:now)
    catch /^Vim\%((\a\+)\)\=:E363:/
      continue
    endtry
    if !empty(l:header.around) && (!empty(l:header.by) || !s:lacks(l:header))
      for l:to in [l:header, l:header.params]
        " It has more than the text says: a macro was read wrong.
        let l:to.made += !empty(l:to.by) && s:lacks(l:to) ? [[[], l:to.by]] : []
      endfor
      return l:header
    endif
    let l:best = empty(l:best.names) ? l:header : l:best
  endfor
  return l:best
endfunction

" The files that have a module or an interface with that name.
function! s:files_of(module) abort
  let l:reply = cavim#lsp#rpc('workspace/symbol', {'query': a:module}, {'handleError': 0})
  let l:found = get(l:reply, 'result', [])
  let l:found = type(l:found) == v:t_list ? filter(copy(l:found), 'index([2, 11], v:val.kind) >= 0 && v:val.name ==# a:module') : []
  return uniq(sort(map(l:found, 'cavim#lsp#fname_from_uri(v:val.location.uri)')))
endfunction

" Whether the module has something now that its text does not show.
function! s:lacks(to) abort
  return !empty(filter(copy(a:to.now), '!has_key(a:to.ports, v:val) && !has_key(a:to.brought, v:val)'))
endfunction

" How many items two lists have in common from the start.
function! s:shared(one, other) abort
  let l:n = 0
  while l:n < min([len(a:one), len(a:other)]) && a:one[l:n] ==# a:other[l:n]
    let l:n += 1
  endwhile
  return l:n
endfunction

" The number of the line up to which s:header() needs the lines: a netlist goes on for long
" behind the header, with nothing that counts.
let s:near_header = 3000
function! s:enough(lines, module) abort
  let l:named = s:lines_with(a:lines, ['\%#=1\C\<' . escape(a:module, '$\') . '[[:alnum:]_$]\@!'])
  let l:named = filter(l:named, 'a:lines[v:val] !~# "\\C\\<end\\%(module\\|interface\\)\\>"')
  let l:to = empty(l:named) ? len(a:lines) : l:named[-1] + s:near_header
  if l:to + s:near_header < len(a:lines)
    for l:word in ['\Cparameter\>', '\C`include\>', '\C`define\>', '\C`undef\>']
      let l:to = match(a:lines, l:word, l:to) < 0 ? l:to : len(a:lines)
    endfor
  endif
  return l:to + s:near_header < len(a:lines) ? l:to : len(a:lines)
endfunction

function! s:header(file, lines, module, now, ...) abort
  let l:to = a:0 ? a:1 : s:enough(a:lines, a:module)
  let l:lines = s:one_line_comments(l:to > 0 ? a:lines[: l:to - 1] : [])
  let l:out = {'names': [], 'ports': {}, 'brought': {}, 'made': [], 'by': '', 'around': [], 'under': {}, 'files': [],
        \ 'set': s:set(l:lines), 'fixed': []}
  let l:params = deepcopy(l:out)
  let l:places = s:marked(l:lines)
  let l:in = {'file': a:file, 'lines': l:lines, 'places': l:places, 'set': copy(l:out.set), 'line': 0,
        \ 'read': {}, 'dirs': [fnamemodify(a:file, ':h')], 'paths': {}, 'texts': {},
        \ 'includes': s:includes(l:lines), 'defines': s:lines_with(l:lines, ['\C^\s*`\%(define\|undef\|include\)\>']),
        \ 'all': l:to < len(a:lines) ? a:lines : []}
  call extend(l:out, {'params': l:params, 'own': l:in.set, 'now': a:now[0]})
  call extend(l:params, {'around': l:out.around, 'own': l:in.set, 'now': a:now[1], 'bodies': []})
  let l:open = [[], []]
  let [l:headers, l:goes_on] = s:headers(l:places, a:module)
  if l:to < len(a:lines) && (l:goes_on || !empty(filter(copy(l:headers), 'get(get(v:val[3][0], -1, []), 0, ";") !=# ";"')))
    return s:header(a:file, a:lines, a:module, a:now, len(a:lines))
  endif
  let l:bodies = l:params.bodies
  for [l:around, l:tokens, l:in.line, l:body] in l:headers
    call add(l:out.around, l:around)
    let l:bodies += len(l:body) > 2 ? [{'in': l:in, 'text': l:in, 'from': l:body[2], 'uses': l:body[3], 'line': -1, 'place': [], 'file': {}}] : []
    let l:counts = [s:counts(l:out), s:counts(l:params)]
    " (to: what the open list belongs to, {} outside of both.)
    let [l:depth, l:list, l:item, l:last, l:to] = [0, 0, [], '', {}]
    for l:one in l:tokens
      let l:t = l:one[0]
      if l:t =~# '^[([{]$'
        " Not `#(` and the arguments of a macro.
        if !l:depth && l:t ==# '('
          let l:list = l:last !~# '^[#`]'
          let l:to = l:list ? l:out : l:last ==# '#' ? l:params : {}
        elseif !empty(l:to)
          call add(l:item, l:one)
        endif
        let l:depth += 1
      elseif l:t =~# '^[])}]$' && l:depth == 1
        let l:depth = 0
        if l:list
          break
        elseif !empty(l:to)
          call s:items(l:in, l:to, l:item)
          let [l:item, l:to] = [[], {}]
        endif
      elseif l:depth
        let l:depth -= l:t =~# '^[])}]$'
        if !empty(l:to)
          call add(l:item, l:one)
        endif
      endif
      " (A directive can stand in front of the list.)
      let l:last = l:t ==# '`' ? l:last : l:t
    endfor
    call s:items(l:in, l:out, l:item)
    call s:items(l:in, l:params, map(l:body[0], 'v:val[0] ==# ";" ? [","] + v:val[1:] : v:val'))
    for l:n in range(2)
      let l:to = [l:out, l:params][l:n]
      let l:macros = s:macros(l:to, l:counts[l:n])
      let l:fixed = s:fixed(l:in, l:macros, l:around)
      let l:to.fixed += l:fixed
      let l:open[l:n] += filter(l:macros, 'index(l:fixed, v:val) < 0')
    endfor
    let [l:todo, l:seen] = [copy(l:body[1]), {}]
    while !empty(l:todo)
      let [l:name, l:place, l:in.line] = remove(l:todo, 0)
      " (One that includes itself has more places each time.)
      let l:key = l:name . string(uniq(sort(copy(l:place))))
      if has_key(l:seen, l:key) || len(l:seen) > 200
        continue
      endif
      let l:seen[l:key] = 1
      call add(l:params.files, s:brings(l:in, l:name, l:place, l:around))
      let l:todo += map(get(l:params.files[-1], 'files', []), '[v:val[0], l:place + s:unguarded(v:val[1], l:params.files[-1].text.set), l:in.line]')
      let l:bodies += has_key(l:params.files[-1], 'text') ? [{'in': l:in, 'text': l:params.files[-1].text, 'from': 0,
            \ 'uses': l:params.files[-1].uses, 'line': l:in.line, 'place': l:place, 'file': l:params.files[-1]}] : []
    endwhile
  endfor
  " Not one that is open in another version of the module.
  call filter(l:out.fixed, 'index(l:open[0], v:val) < 0')
  call filter(l:params.fixed, 'index(l:open[1], v:val) < 0')
  return l:out
endfunction

" Those of macros that the module's file always defines at line in.line; the header stands at
" place.  (Not the one of `ifndef FILE_SV around it all: that is settled with around.)
function! s:fixed(in, macros, place) abort
  return filter(copy(a:macros), 'index(a:place, [v:val, 0]) < 0 && s:always(a:in, v:val, a:place)')
endfunction

" How many places each item of to has.
function! s:counts(to) abort
  return map([a:to.ports, a:to.brought], {_, items -> map(copy(items), 'len(v:val)')})
endfunction

" The macros of the places in to that came behind counts.
function! s:macros(to, counts) abort
  let l:places = map([a:to.ports, a:to.brought], {n, items -> values(map(copy(items), {name, all -> all[get(a:counts[n], name, 0) :]}))})
  return uniq(sort(map(flattennew(l:places, 3), 'v:val[0]')))
endfunction

" What an `include file at line in.line, there at place, in the body of a module, there at
" around, brings: name, params ({name: [its places]}: the parameters that it declares as the
" body does; v:null when its text is not found), text, place, files (what it
" includes itself), fixed (the macros that the file of the module always defines there).
function! s:brings(in, name, place, around) abort
  let l:out = {'name': a:name, 'params': v:null, 'place': a:place, 'fixed': []}
  let l:path = s:included(a:in, a:name)
  if empty(l:path)
    return l:out
  endif
  let l:out.text = s:read(a:in, l:path)
  let [l:tokens, l:out.files, l:from, l:out.uses] = s:body(l:out.text.places, 0, -1, {'open': [], 'off': 0, 'want': ''}, [])
  let l:to = {'names': [], 'ports': {}, 'brought': {}, 'made': [], 'by': '', 'set': []}
  call s:items(a:in, l:to, map(l:tokens, '[v:val[0] ==# ";" ? "," : v:val[0], a:place + s:unguarded(v:val[1], l:out.text.set)]'))
  if empty(l:to.made)
    let l:out.params = extend(l:to.ports, l:to.brought)
    let l:macros = map(matchstrlist(l:out.text.lines, '\C`\%(ifn\=def\|elsif\)\s\+\zs\h[[:alnum:]_$]*'), 'v:val.text') + map(copy(a:place), 'v:val[0]')
    let l:out.fixed = s:fixed(a:in, uniq(sort(l:macros)), a:around)
  endif
  return l:out
endfunction

" What the macros in the bodies of params bring, see s:header(): `X_D with `parameter D = 2;`.
" It is read only when a parameter is looked for that stands nowhere else.  (A macro whose
" text is not found brings nothing: most are no declarations.)
function! s:more(params) abort
  for l:body in remove(a:params, 'bodies')
    let [l:in, l:text, l:file] = [l:body.in, l:body.text, l:body.file]
    if !empty(l:file) && l:file.params is v:null
      continue
    endif
    " (What an `include file brings is its own: s:may_bring().)
    let l:out = empty(l:file) ? a:params : {'names': [], 'ports': {}, 'brought': {}, 'made': [], 'by': '', 'set': []}
    if l:text is l:in && !empty(l:in.all)
      if empty(l:body.uses) && match(l:in.all, '\%#=1' . s:call, l:body.from) < 0
        continue
      endif
      let l:text = {'lines': s:one_line_comments(copy(l:in.all)), 'set': l:in.set}
    endif
    let l:to = match(l:text.lines, '\C\<end\%(module\|interface\)\>', l:body.from)
    let l:lines = l:text.lines[l:body.from : l:to]
    let l:line = l:in.line
    try
      let l:in.line = l:body.line < 0 ? l:body.from + len(l:lines) : l:body.line
      let l:names = uniq(sort(map(matchstrlist(l:lines, '\%#=1' . s:call . '[[:alnum:]_$]*'), 'v:val.text')))
      call filter(l:names, 's:has(l:in, l:out, v:val[1:], "parameter", 1, {})')
      let l:which = '\C\%(' . join(map(l:names, 'escape(v:val, "$")'), '\|') . '\)[[:alnum:]_$]\@!'
      for l:n in empty(l:names) ? [] : filter(s:lines_with(l:lines, [l:which]), '!s:of_define(l:lines, v:val)')
        let l:body.uses += map(matchstrlist([s:blank(l:lines[l:n])], l:which), '[l:body.from + l:n, v:val.byteidx]')
      endfor
      for [l:n, l:col] in uniq(sort(l:body.uses))
        let l:in.line = l:body.line < 0 ? l:n : l:body.line
        let l:text.places = has_key(l:text, 'places') ? l:text.places : s:marked(l:text.lines)
        let l:place = l:body.place + s:unguarded(cavim#inst#place_at(l:text.places, l:n, l:col), l:text.set)
        " (With its arguments, which can go on over many lines.)
        let [l:tokens, l:end, l:depth] = [map(matchstrlist([strpart(l:text.lines[l:n], l:col)], s:value_token), 'v:val.text'), 0, 0]
        let l:stop = min([l:n + 200, len(l:text.lines) - 1])
        while l:depth || !l:end && get(l:tokens, 1, '(') ==# '('
          if l:end + 1 < len(l:tokens)
            let l:end += 1
            let l:depth += (l:tokens[l:end] =~# '^[([{]$') - (l:tokens[l:end] =~# '^[])}]$')
          elseif l:n < l:stop
            let l:n += 1
            let l:tokens += map(matchstrlist([l:text.lines[l:n]], s:value_token), 'v:val.text')
          else
            break
          endif
        endwhile
        call s:items(l:in, l:out, map(l:tokens[: l:end], '[v:val, l:place]'))
      endfor
      if !empty(l:file)
        for l:items in [l:out.ports, l:out.brought]
          call map(l:items, 'extend(v:val, get(l:file.params, v:key, []))')
          call extend(l:file.params, l:items)
        endfor
        let l:file.params = empty(l:out.made) ? l:file.params : v:null
      endif
    catch /^Vim\%((\a\+)\)\=:E363:/
    finally
      let l:in.line = l:line
    endtry
  endfor
endfunction

" Whether file, one of files, may bring parameter name, for given as s:there() has it.
function! s:may_bring(file, name, given) abort
  if a:file.params is v:null
    return 1
  elseif has_key(a:file.params, a:name)
    return s:there(s:settled(a:file.params[a:name], a:file.fixed), a:given) > 0
  endif
  " s:body() does not see what a macro brings, nor all that is behind a covergroup: a line
  " under a condition with a macro and the name, or with `parameter` and `name =`.
  let l:name = '\<' . escape(a:name, '$\') . '[[:alnum:]_$]\@!'
  let l:line = '\C^\s*`\%(define\|undef\|include\|ifn\=def\|els\|endif\)\@!\h.*' . l:name
        \ . '\|\<parameter\>.*' . l:name . '\s*\%(\[[^]]*\]\s*\)*=[^=]'
  let l:n = match(a:file.text.lines, '\C' . l:name)
  while l:n >= 0
    if substitute(a:file.text.lines[l:n], '//.*\|/\*.\{-}\*/', '', 'g') =~# l:line
      let l:place = a:file.place + s:unguarded(cavim#inst#place_at(a:file.text.places, l:n, 0), a:file.text.set)
      if !empty(l:place) && s:there(s:settled([l:place], a:file.fixed), a:given)
        return 1
      endif
    endif
    let l:n = match(a:file.text.lines, '\C' . l:name, l:n + 1)
  endwhile
  return 0
endfunction

" The items of a list, from its tokens.
function! s:items(in, to, tokens) abort
  let [l:depth, l:item] = [0, []]
  for l:one in match(map(copy(a:tokens), 'v:val[0]'), '^`.') < 0 ? a:tokens : s:expanded(a:in, a:to, a:tokens)
    let l:t = l:one[0]
    if l:t =~# '^[([{]$'
      let l:depth += 1
    elseif l:t =~# '^[])}]$'
      let l:depth -= 1
    elseif l:depth
      continue
    elseif l:t ==# ','
      call s:header_item(a:to, l:item)
      let l:item = []
    elseif l:t[0] ==# "\x01"
      for l:name in split(l:t[1:])
        if !has_key(a:to.ports, l:name) && !has_key(a:to.brought, l:name)
          call add(a:to.names, l:name)
        endif
        let a:to.ports[l:name] = get(a:to.ports, l:name, []) + [l:one[1]]
      endfor
    else
      call add(l:item, l:one)
    endif
  endfor
  call s:header_item(a:to, l:item)
endfunction

" Whether the module's file always defines macro name at its header, which stands at place.
function! s:always(in, name, place) abort
  let l:is = 0
  for l:m in index(a:in.set, a:name) < 0 ? [] : matchstrlist(a:in.lines, '\C`\%(define\|undef\)\s\+' . escape(a:name, '$') . '[[:alnum:]_$]\@!')
    if l:m.idx < a:in.line
      let l:there = s:there([s:unguarded(cavim#inst#place_at(a:in.places, l:m.idx, 0), a:in.set)], [[a:place]])
      let l:is = l:m.text =~# '`define' ? l:is || l:there == 2 : l:is && !l:there
    endif
  endfor
  return l:is
endfunction

" Whether one of the places in any is there: 0 never, 1 with some macros, 2 with all
" of those that every list in given allows.
function! s:there(any, given) abort
  let l:macros = uniq(sort(map(flattennew(a:given + [a:any], 2), 'v:val[0]')))
  if index(a:any, []) >= 0 || len(l:macros) > 10
    return index(a:any, []) >= 0 ? 2 : 1
  endif
  let l:seen = {}
  for l:n in range(float2nr(pow(2, len(l:macros))))
    let l:is = {}
    for l:i in range(len(l:macros))
      let l:is[l:macros[l:i]] = and(l:n, float2nr(pow(2, l:i))) > 0
    endfor
    let l:holds = map(a:given + [a:any], {_, places -> !empty(filter(copy(places), {_, p -> empty(filter(copy(p), {_, c -> l:is[c[0]] != c[1]}))}))})
    if index(l:holds[: -2], 0) < 0
      let l:seen[l:holds[-1]] = 1
    endif
  endfor
  return len(l:seen) == 2 ? 1 : has_key(l:seen, 1) ? 2 : 0
endfunction

" Those of places that can be there, as text, without the conditions that given has.
function! s:texts(places, given) abort
  let l:texts = []
  for l:one in filter(copy(a:places), 's:there([v:val], a:given)')
    let l:texts += [join(map(filter(copy(l:one), 'index(l:one, v:val) == v:key && s:there([[v:val]], a:given) < 2'),
          \ 'v:val[0] ==# "translate_off" ? v:val[0] : v:val[0] =~# "^`" ? "a condition in " . v:val[0] : (v:val[1] ? "`ifdef " : "`ifndef ") . v:val[0]'))]
  endfor
  return join(filter(l:texts, 'index(l:texts, v:val) == v:key'), ' or ')
endfunction

" The places without what the macros in fixed settle, which are always defined.
function! s:settled(places, fixed) abort
  let l:out = []
  for l:place in a:places
    if empty(filter(copy(l:place), '!v:val[1] && index(a:fixed, v:val[0]) >= 0'))
      call add(l:out, filter(copy(l:place), 'index(a:fixed, v:val[0]) < 0'))
    endif
  endfor
  return l:out
endfunction

" What a port stands under in the text of its module, and an instance at place does
" not, as text: `ifdef A `ifndef B; '' for one that is always or never there beside
" it.  made: a macro or an `include seems to bring it.  hand: AutoInst does not write
" such a condition.  put: the text without the macros that the module's file always
" defines; there: 0 never with those, 1 under put, 2 always; own: whether that file
" defines one of the others under a condition.  doubt: the text of the macro or the
" `include is not found, or does not name it.
let s:sure = {'text': '', 'made': 0, 'hand': 0, 'put': '', 'there': 1, 'own': 0, 'doubt': 0}
function! cavim#inst#under(header, name, place) abort
  let l:ports = get(a:header, 'ports', {})
  if get(l:ports, a:name, []) ==# [[]] || empty(l:ports) && empty(get(a:header, 'brought', {}))
        \ && empty(get(a:header, 'made', [])) && empty(get(a:header, 'files', [])) && empty(get(a:header, 'bodies', []))
    return s:sure
  endif
  if !empty(get(a:header, 'bodies', [])) && !has_key(l:ports, a:name) && !has_key(a:header.brought, a:name)
    call s:more(a:header)
  endif
  let l:key = a:name . string(a:place)
  if has_key(a:header.under, l:key)
    return a:header.under[l:key]
  endif
  let l:made = !has_key(l:ports, a:name)
  let l:out = extend({'made': l:made, 'hand': l:made}, s:sure, 'keep')
  let a:header.under[l:key] = l:out
  let l:given = [a:header.around, [a:place]]
  let l:places = get(l:ports, a:name, []) + get(a:header.brought, a:name, [])
  let l:doubt = []
  if empty(l:places)
    let l:places = map(copy(a:header.made), 'v:val[0]')
    let l:doubt = filter(copy(a:header.made), 's:there([v:val[0]], l:given) == 2')
    let l:doubt = map(l:doubt, 'v:val[1]') + map(filter(copy(a:header.files),
          \ {_, f -> s:may_bring(f, a:name, l:given)}), '"`include \"" . v:val.name . "\""')
  elseif l:made && !empty(a:header.now) && index(a:header.now, a:name) < 0 && s:there(l:places, l:given) == 2
    " Another text of the macro counts now.
    let l:doubt = [a:header.by]
  endif
  if !empty(l:doubt)
    call extend(l:out, {'text': 'a condition in ' . l:doubt[0], 'put': 'a condition in ' . l:doubt[0], 'doubt': 1})
    return l:out
  elseif empty(l:places) || s:there(l:places, l:given) != 1
    return l:out
  endif
  let l:out.text = s:texts(l:places, l:given)
  let l:macros = filter(map(flattennew(l:places, 1), 'v:val[0]'), 'l:out.text =~# "\\C\\<" . escape(v:val, "$") . "\\>"')
  let l:out.hand = l:made || l:out.text =~# ' or \|translate_off' || !empty(filter(copy(l:macros), 'index(a:header.set, v:val) >= 0'))
  " (Only for the module: the instance can stand where such a macro is not defined.)
  let l:places = s:settled(l:places, a:header.fixed)
  let l:out.there = s:there(l:places, l:given)
  let l:out.put = l:out.there == 1 ? s:texts(l:places, l:given) : ''
  let l:out.own = !empty(filter(l:macros, 'index(a:header.own, v:val) >= 0 && index(a:header.fixed, v:val) < 0 && l:out.put =~# "\\C\\<" . escape(v:val, "$") . "\\>"'))
  return l:out
endfunction

" [[what cavim#inst#under() says, names], ...]: the names that it says the same of, in
" their order; without those that are always there beside an instance at place.
function! cavim#inst#by_condition(header, names, place) abort
  let l:out = []
  for l:name in a:names
    let l:under = cavim#inst#under(a:header, l:name, a:place)
    let l:same = filter(copy(l:out), 'v:val[0] ==# l:under')
    if empty(l:under.text)
      continue
    elseif empty(l:same)
      call add(l:out, [l:under, [l:name]])
    else
      call add(l:same[0][1], l:name)
    endif
  endfor
  return l:out
endfunction

" .a_o, .b_o and 3 more; a:1: how many by name, else 3.
function! cavim#inst#names(names, ...) abort
  let l:max = get(a:000, 0, 3)
  return join(map(a:names[: l:max - 1], '"." . v:val'), ', ') . (len(a:names) > l:max ? printf(' and %d more', len(a:names) - l:max) : '')
endfunction

" CompleteDone: a module item accepted alone on a module-body line.
function! cavim#inst#complete_done() abort
  call cavim#inst#on_completed(get(v:completed_item, 'user_data', ''),
        \ get(v:completed_item, 'word', ''))
endfunction

" LSP item a:item whose label a:word was just inserted before the cursor.
function! cavim#inst#on_completed(item, word) abort
  if !get(cavim#config(), 'inst_complete', 1)
    return
  endif
  let l:item = a:item
  let l:word = a:word
  if type(l:item) != v:t_dict || empty(l:word)
        \ || get(l:item, 'kind', 0) != 9 || get(l:item, 'detail', '') !~# '^module\>'
    return
  endif
  let l:lnum = line('.')
  if getline(l:lnum) !~# '\C^\s*\V' . escape(l:word, '\') . '\m\s*$' || !s:in_module_body(l:lnum)
    return
  endif
  " Text may not change inside CompleteDone.
  let l:ctx = {'win': win_getid(), 'tick': b:changedtick, 'lnum': l:lnum, 'word': l:word}
  call timer_start(0, {-> s:expand_completed(l:ctx)})
endfunction

function! s:expand_completed(ctx) abort
  if win_getid() != a:ctx.win || b:changedtick != a:ctx.tick
        \ || getline(a:ctx.lnum) !~# '\C^\s*\V' . escape(a:ctx.word, '\') . '\m\s*$'
    return
  endif
  if !cavim#preproc#can_insert(a:ctx.lnum)
    return
  endif
  let l:module = substitute(a:ctx.word, '^\\', '', '')
  let l:inst = cavim#inst#default_name(l:module)
  if !cavim#inst#expand(a:ctx.lnum, l:module, l:inst) || expand('<cword>') !=# l:inst
    return
  endif
  " The user is still typing: the next word names the instance (Select mode).
  " As keys: Insert mode ends only in Vim's own loop, not inside this timer.
  call s:select(line('.'), virtcol('.'), len(l:inst))
endfunction

" Below a module header's `;` and above its endmodule.
function! s:in_module_body(lnum) abort
  let l:save = getcurpos()
  call cursor(a:lnum, 1)
  let l:m = search('\C^\s*\%(module\|endmodule\)\>', 'bnW')
  call setpos('.', l:save)
  if l:m == 0 || getline(l:m) =~# '^\s*endmodule'
    return 0
  endif
  " The header ends at the first `;` after `module`.
  for l:l in range(l:m, a:lnum - 1)
    if getline(l:l) =~# ';'
      return 1
    endif
  endfor
  return 0
endfunction

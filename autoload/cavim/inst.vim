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
  let l:name = substitute(l:tpl, '\C{MODULE}', toupper(a:module), 'g')
  let l:name = substitute(l:name, '\C{module}', a:module, 'g')
  let l:user = get(g:, 'cavim', {})
  let l:pattern = type(l:user) == v:t_dict && has_key(l:user, 'inst_name') ? ''
        \ : s:pattern(cavim#toml#value(expand('%:p'), 'lint.naming', 'instance_pattern'))
  if !empty(l:pattern)
    for l:try in [l:name, 'i_' . a:module, 'u_' . a:module]
      if l:try =~# l:pattern
        return l:try
      endif
    endfor
  endif
  return l:name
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
  call setline(a:lnum, l:indent . a:module . ' ' . a:inst . ' ();')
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
  let l:hit = search('\C\%' . a:lnum . 'l\<' . a:module . '\>\_.\{-}\zs\.\@1<!\<' . a:inst . '\>\_s*\%((\|\[\|;\|$\)', 'cW')
  if l:hit == 0
    call cursor(a:lnum, len(l:indent) + len(a:module) + 2)
  endif
  if l:ok
    let b:cavim_inst_tab = {'lnum': a:lnum, 'module': a:module, 'name_lnum': line('.')}
    call s:tab_mark(a:lnum, len(l:indent) + 1, len(a:module))
    call s:shorten(line('.'))
    if a:0 && a:1 isnot v:null && a:1 !~# '\S'
      call s:keep_apart()
    endif
  endif
  " The last thing done: an edit behind it clears the line it stands on.
  if !l:ok
    call cavim#ui#warn('Inst: AutoInst found no ports for ' . a:module)
  elseif l:action.title =~# ', \%(default kept for\|connected by name:\) '
    " (It is written: what the names and the parameters are, no fault.)
    call cavim#ui#result(substitute(l:action.title, '^AutoInst: expand \S\+,', 'Inst ' . a:module . ':', ''), 'None')
  endif
  return l:ok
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
    let l:whole = l:line =~# '^\s*\.\h'
    for l:part in split(l:whole ? l:line : substitute(l:line, '^.*(\s*\ze\.\h', '', ''), '\%()\|\w\)\s*,\s*\zs\ze\.\h')
      let l:m = matchlist(l:part, '\C^\(\s*\)\(\.\h[[:alnum:]_$]*\)\%(\(\s*\)(\(.*\))\)\=\s*,\=\s*\%()\s*;\s*\)\=\%(\/[/*].*\)\=$')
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
  let l:width = max(filter(copy(l:cols), 'count(l:cols, v:val) * 2 > len(l:cols)'))
  let l:blanks = empty(l:inner) ? -1 : len(filter(copy(l:inner), 'v:val =~# "^\\s.*\\s$"')) * 2 > len(l:inner)
  let l:spans = uniq(sort(map(copy(l:inner), 'strlen(v:val)'), 'n'))
  return {'indent': l:indent is v:null ? a:default : l:indent, 'gap': empty(l:gaps) ? 0 : min([min(l:gaps), 1]),
        \ 'width': max(l:gaps) > (len(l:cols) == 1) ? l:width : 0, 'blanks': l:blanks,
        \ 'span': len(l:inner) > 1 && len(l:spans) == 1 && match(l:inner, l:blanks > 0 ? '\S\s\s$' : '\S\s$') >= 0 ? l:spans[0] : 0}
endfunction

" `.port(net)` in that style; an open one stays `()`.
function! cavim#inst#binding(port, net, style) abort
  return '.' . a:port . repeat(' ', max([a:style.gap, a:style.width - strlen(a:port) - 1]))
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
  if empty(l:at) || getline(l:at.lnum) !~# '\C^\s*' . l:at.module . '\>' || line('.') < l:at.lnum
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
      let [l:name, l:from, l:to] = matchstrpos(l:text, '\h\w*\ze\s*(\s*$')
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
  let l:from = a:text =~# '^\s*//' ? -1 : matchend(a:text, '^.\{-}\.\h\w*\s*(')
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
    let l:from = matchend(a:text, '^\s*,\s*\.\h\w*\s*(', l:to + 1)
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
  let l:module = l:a[0]
  let l:inst = len(l:a) > 1 ? l:a[1] : cavim#inst#default_name(l:module)
  " (With the cursor on `endmodule`: in front of it.)
  let l:lnum = cavim#inst#behind_item(max([1, line('.') - (getline('.') =~# '\C^\s*endmodule\>')]))
  if !cavim#preproc#can_insert(l:lnum + (getline(l:lnum) !~# '^\s*\%(' . l:module . '\)\=\s*$'))
    return 0
  endif
  let l:before = getline(l:lnum)
  " (The name of the module alone, typed before the command: that line.)
  if l:before !~# '^\s*\%(' . l:module . '\)\=\s*$'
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
let s:unclosed = '\%#=1^\%([^/"]*\%("[^"\\]*"[^/"]*\)*\%(//.*\)\=$\)\@!.*'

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

" The numbers from 0 of the lines with one of the patterns.  All of them when a line
" is too long for the pattern (E363, from about 10,000 characters): slower, not wrong.
function! s:lines_with(lines, patterns) abort
  let l:at = []
  try
    for l:pattern in a:patterns
      let l:at += map(matchstrlist(a:lines, l:pattern), 'v:val.idx')
    endfor
  catch /^Vim\%((\a\+)\)\=:E363:/
    return range(len(a:lines))
  endtry
  return uniq(sort(l:at, 'n'))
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
  let l:done = 0
  let l:some = s:lines_with(a:lines, ['/\*', '"'])
  for l:i in map(s:lines_with(map(copy(l:some), 'a:lines[v:val]'), [s:unclosed]), 'l:some[v:val]')
    while l:i >= l:done
      let l:line = a:lines[l:i]
      let l:at = match(s:blank(l:line), '/\*\|"')
      if l:at < 0
        break
      endif
      let a:lines[l:i] = strpart(l:line, 0, l:at)
      let l:quote = l:line[l:at] ==# '"'
      if l:quote && l:line !~# '\\$'
        " A string without its end, as while it is typed: to the end of the line.
        break
      endif
      let l:end = l:quote ? '^\%(\\.\|[^"\\]\)*"' : '\*/'
      let l:to = match(a:lines, l:end, l:i + 1)
      let l:done = l:to < 0 ? len(a:lines) : l:to
      for l:k in range(l:i + 1, l:done - 1)
        let a:lines[l:k] = ''
      endfor
      if l:to >= 0
        " Another one may start behind the end.
        let l:at = matchend(a:lines[l:to], l:end)
        let a:lines[l:to] = repeat(' ', l:at) . strpart(a:lines[l:to], l:at)
        let l:i = l:to
      endif
    endwhile
  endfor
  return a:lines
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
  if getline(l:lnum) !~# '^\s*' . l:word . '\s*$' || !s:in_module_body(l:lnum)
    return
  endif
  " Text may not change inside CompleteDone.
  let l:ctx = {'win': win_getid(), 'tick': b:changedtick, 'lnum': l:lnum, 'word': l:word}
  call timer_start(0, {-> s:expand_completed(l:ctx)})
endfunction

function! s:expand_completed(ctx) abort
  if win_getid() != a:ctx.win || b:changedtick != a:ctx.tick
        \ || getline(a:ctx.lnum) !~# '^\s*' . a:ctx.word . '\s*$'
    return
  endif
  if !cavim#preproc#can_insert(a:ctx.lnum)
    return
  endif
  let l:inst = cavim#inst#default_name(a:ctx.word)
  if !cavim#inst#expand(a:ctx.lnum, a:ctx.word, l:inst) || expand('<cword>') !=# l:inst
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

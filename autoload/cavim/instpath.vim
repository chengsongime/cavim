" Instance paths (REVIEW RTL-C, shared with the favourites of RTL-I):
" "CHIP_TOP.U_CORE.U_FIFO", the tree root's module name then the instance
" names down to the instance, in their real case.
"
" A module used more than once has one path per instance, so a path is never
" guessed from the file name: a jump from RtlTree remembers the path of the
" row in that window (two windows on one file may hold two paths), for as long
" as the design has that instance; otherwise
" the paths come from the instance index (with generate block names and array
" indices) and, when there are several, the user picks one.  The module is the
" one the cursor is in, wherever it is in its file.

if exists('g:autoloaded_cavim_instpath')
  finish
endif
let g:autoloaded_cavim_instpath = 1

" Path of tree row idx (0-based in line_data): the root's module, then each
" ancestor's instance name.  Hidden instance names or folds do not matter:
" the row data keeps them.
function! cavim#instpath#tree_path(line_data, idx) abort
  let l:parts = []
  let l:want = get(a:line_data[a:idx], 'depth', 0)
  let l:i = a:idx
  while l:i >= 0
    let l:d = a:line_data[l:i]
    if !has_key(l:d, 'guide') && get(l:d, 'depth', -1) == l:want
      call insert(l:parts, l:want == 0 ? l:d.name : get(l:d, 'inst', ''))
      let l:want -= 1
      if l:want < 0
        break
      endif
    endif
    let l:i -= 1
  endwhile
  return join(l:parts, '.')
endfunction

" The module the cursor is in, or '' (between modules, in an interface or a
" package).  The server knows, also for a name on the next line, an attribute,
" a comment or an inactive `ifdef branch that looks like a module.
function! cavim#instpath#cursor_module() abort
  if cavim#lsp#has_command('moduleAt') && index(cavim#config().filetypes, &filetype) >= 0
    call listener_flush(bufnr('%'))
    let l:r = cavim#lsp#execute('lazyverilog.moduleAt', [cavim#lsp#buffer_uri(), line('.'), col('.')])
    if l:r.ok && type(l:r.result) == v:t_dict
      return l:r.result.module
    endif
  endif
  " Not answered (no such server, not a file it has): the text above.
  let l:head = '\C^\s*\%((\*.\{-}\*)\s*\)*\%(macro\)\=module\s\+\h'
  let l:lnum = search(l:head . '\|^\s*\%(endmodule\|interface\|package\)\>', 'bcnW', 0, 0, function('s:in_comment'))
  return l:lnum > 0 ? matchstr(getline(l:lnum), l:head[:-3]
        \ . '\%(\%(automatic\|static\)\s\+\)\=\zs\h\w*') : ''
endfunction

" The module a command without a name is about: the one the cursor is in, or the
" only one of the file when the cursor is above or below it (a licence, imports).
" Not for what writes at the cursor.
function! cavim#instpath#module() abort
  let l:module = cavim#instpath#cursor_module()
  if !empty(l:module) || index(cavim#config().filetypes, &filetype) < 0
    return l:module
  endif
  let l:view = winsaveview()
  let l:head = '\C^\s*\%((\*.\{-}\*)\s*\)*\%(macro\)\=module\s\+\%(\%(automatic\|static\)\s\+\)\=\zs\h\w*'
  let l:names = {}
  try
    " In an interface or a package: not about a module.
    let l:unit = search('\C^\s*\%(end\)\=\%(interface\|package\|program\)\>', 'bcnW', 0, 0, function('s:in_comment'))
    if l:unit > 0 && getline(l:unit) !~# '^\s*end'
      return ''
    endif
    call cursor(1, 1)
    let l:flags = 'cW'
    while len(l:names) < 2 && search(l:head, l:flags, 0, 0, function('s:in_comment')) > 0
      let l:names[matchstr(getline('.'), '\h\w*', col('.') - 1)] = 1
      let l:flags = 'W'
    endwhile
  finally
    call winrestview(l:view)
  endtry
  return len(l:names) == 1 ? keys(l:names)[0] : ''
endfunction

function! s:in_comment() abort
  return searchpair('/\*', '', '\*/', 'bnW') > 0
endfunction

" instanceIndex spans registered projects. Discard roots owned by another
" TOML before resolving duplicate names. Do not modify the shared B1 cache.
function! cavim#instpath#index(uri, item) abort
  let l:idx = cavim#index#module(a:uri, a:item)
  if !has_key(l:idx, 'roots')
    return {'error': get(l:idx, 'error', 'instance index unavailable')}
  endif
  let l:toml = cavim#eda#find_toml(expand('%:p'))
  let l:allowed = {}
  let l:roots = []
  for l:root in l:idx.roots
    let l:owner = cavim#eda#find_toml(cavim#lsp#fname_from_uri(l:root.file_uri))
    if empty(l:owner) || l:owner ==# l:toml
      call add(l:roots, l:root)
      let l:allowed[l:root.file_uri] = 1
    endif
  endfor
  " (design_complete: only below other tops than [design].top something is missing)
  return {'roots': l:roots, 'complete': get(l:idx, 'complete', 0) || get(l:idx, 'design_complete', 0),
        \ 'unresolved': get(l:idx, 'unresolved', []), 'parsing': get(l:idx, 'parsing', 0),
        \ 'not_elaborated': get(l:idx, 'not_elaborated', []),
        \ 'parents': get(l:idx, 'parents', []), 'groups': filter(copy(l:idx.groups), 'has_key(l:allowed, v:val.files[0])')}
endfunction

" For generated instances a source path can omit several scopes. Follow
" the indexed module chains using B3's direct-child wildcard: one request per
" level for all routes (and top) together, and none twice for one parent, for
" a design has thousands.  Preserve the exact instance names and bounds
" returned by slang.
" A route is [modules] or [modules, the instance name at each level]: only
" those of that name.  A list of [path, path of its parent] for each route.
function! s:generated(uri, routes) abort
  if empty(a:routes)
    return []
  endif
  let l:now = map(copy(a:routes), '[[v:val[0][0], ""]]')
  let l:on_the_way = {}
  for l:route in a:routes
    for l:m in l:route[0]
      let l:on_the_way[l:m] = 1
    endfor
  endfor
  " The paths of the children of each parent, by module.
  let l:below = {}
  for l:level in range(1, max(map(copy(a:routes), 'len(v:val[0])')) - 1)
    let l:ask = {}
    for l:i in range(len(a:routes))
      if l:level < len(a:routes[l:i][0])
        for [l:path, l:parent] in l:now[l:i]
          if !has_key(l:below, l:path)
            let l:below[l:path] = {}
            let l:top = matchstr(l:path, '^[^.]*')
            let l:ask[l:top] = add(get(l:ask, l:top, []), l:path . '.*')
          endif
        endfor
      endif
    endfor
    for l:paths in values(l:ask)
      for l:inst in values(cavim#width#query(a:uri, l:paths, 'names'))
        if !has_key(l:on_the_way, l:inst.module)
          continue
        endif
        " A generate block's name is part of the instance's.
        let l:parent = l:inst.path
        while !empty(l:parent) && (!has_key(l:below, l:parent) || l:parent ==# l:inst.path)
          let l:parent = strpart(l:parent, 0, max([strridx(l:parent, '.'), 0]))
        endwhile
        if empty(l:parent)
          continue
        endif
        let l:below[l:parent][l:inst.module] = add(get(l:below[l:parent], l:inst.module, []), l:inst.path)
      endfor
    endfor
    for l:i in range(len(a:routes))
      let l:modules = a:routes[l:i][0]
      if l:level < len(l:modules)
        let l:name = len(a:routes[l:i]) > 1 ? matchstr(a:routes[l:i][1][l:level], '^[^[]*') : ''
        let l:next = []
        for [l:parent, l:above] in l:now[l:i]
          for l:path in get(l:below[l:parent], l:modules[l:level], [])
            if empty(l:name) || matchstr(l:path, '[^.[]*\ze\%(\[[^.]*\)\=$') ==# l:name
              call add(l:next, [l:path, l:parent])
            endif
          endfor
        endfor
        let l:now[l:i] = l:next
      endif
    endfor
  endfor
  return l:now
endfunction

" [path, path of its parent] for the instances of groups in index, in the order
" of the hierarchy.  Where the index has only what the source says, those that
" slang finds there.
function! cavim#instpath#resolved(uri, index, groups) abort
  let l:known = []
  let l:routes = {}
  for l:g in a:groups
    if get(l:g, 'requires_elaboration', 0) && !get(l:g, 'elaborated', 0)
      for l:path in cavim#index#paths(a:index, l:g)
        let l:routes[l:path] = [l:g.modules, split(l:path, '\.')]
      endfor
    else
      call add(l:known, l:g)
    endif
  endfor
  let l:found = {}
  for l:pairs in s:generated(a:uri, values(l:routes))
    for l:pair in l:pairs
      let l:found[l:pair[0]] = l:pair
    endfor
  endfor
  return cavim#index#ordered_pairs(a:index, l:known) + map(sort(keys(l:found)), 'l:found[v:val]')
endfunction

" The tops that count: a real filelist also holds modules nothing instantiates,
" and their instances are not in the chip or its waveform. [] when nobody said.
function! s:tops(index) abort
  let l:roots = map(copy(a:index.roots), 'v:val.module_name')
  let l:map = cavim#eda#config(cavim#eda#find_toml(expand('%:p'))).wave_scope
  let l:tops = type(l:map) == v:t_dict ? filter(keys(l:map), 'index(l:roots, v:val) >= 0') : []
  let l:toml = cavim#eda#find_toml(expand('%:p'))
  if empty(l:tops) && !empty(l:toml)
    let l:tops = filter([cavim#eda#read_design(l:toml).top], 'index(l:roots, v:val) >= 0')
  endif
  return l:tops
endfunction

" The instances of module in index: paths (sorted), others (below roots that
" are not among tops), tops, and whether the hierarchy they are in is complete.
function! cavim#instpath#find(uri, module, index) abort
  let l:tops = s:tops(a:index)
  let l:complete = get(a:index, 'complete', 0)
  if !l:complete && !empty(l:tops) && !a:index.parsing
    let l:complete = empty(filter(copy(a:index.unresolved), 'index(l:tops, matchstr(v:val.path, "^[^.]*")) >= 0'))
  endif
  let l:out = {'paths': [], 'others': [], 'tops': l:tops, 'complete': l:complete}
  for l:root in a:index.roots
    if l:root.module_name ==# a:module && l:root.file_uri ==# a:uri
      call add(empty(l:tops) || index(l:tops, a:module) >= 0 ? l:out.paths : l:out.others, a:module)
    endif
  endfor
  let l:seen = {}
  let l:routes = []
  for l:g in a:index.groups
    if l:g.module_name !=# a:module
      continue
    endif
    let l:into = empty(l:tops) || index(l:tops, l:g.modules[0]) >= 0 ? l:out.paths : l:out.others
    if get(l:g, 'requires_elaboration', 0) && !get(l:g, 'elaborated', 0)
      let l:key = join(l:g.modules, '.')
      if !has_key(l:seen, l:key)
        let l:seen[l:key] = 1
        " Elaborating a design nobody asked about is not worth the wait.
        if l:into is l:out.others
          call extend(l:into, cavim#index#paths(a:index, l:g)[:0])
        else
          call add(l:routes, [l:g.modules])
        endif
      endif
    else
      call extend(l:into, cavim#index#paths(a:index, l:g))
    endif
  endfor
  for l:pairs in s:generated(a:uri, l:routes)
    call extend(l:out.paths, map(l:pairs, 'v:val[0]'))
  endfor
  call uniq(sort(l:out.paths))
  call uniq(sort(l:out.others))
  return l:out
endfunction

" The elaborated paths of a row of the source tree, which has no generate block
" names and array indices: several for a row in a generate loop.
function! cavim#instpath#elaborated(uri, module, path) abort
  return s:check(a:uri, a:module, a:path, 1)
endfunction

" The instances of module that path stands for in the design as it is now, []
" when it is gone.  With source, path may lack the generate block names.
function! s:check(uri, module, path, source) abort
  if stridx(a:path, '.') < 0
    return a:path ==# a:module ? [a:path] : []
  endif
  let l:idx = cavim#index#get(a:uri, [a:path])
  if !has_key(l:idx, 'instances')
    return [a:path]
  endif
  let l:paths = []
  for l:i in l:idx.instances
    if l:i.module_name !=# a:module || !a:source && l:i.hierarchical_path !=# a:path
      continue
    elseif get(l:i, 'requires_elaboration', 0) && !get(l:i, 'elaborated', 0)
      call extend(l:paths, filter(map(s:generated(a:uri, [[l:i.modules, split(l:i.hierarchical_path, '\.')]])[0],
            \ 'v:val[0]'), 'a:source || v:val ==# a:path'))
    else
      call add(l:paths, l:i.hierarchical_path)
    endif
  endfor
  " Below a module that is no top: a tree can be rooted at one.
  if empty(l:paths) && get(get(cavim#width#query(a:uri, [a:path]), a:path, {}), 'module', '') ==# a:module
    return [a:path]
  endif
  return uniq(sort(l:paths))
endfunction

" The top of each path, once.
function! cavim#instpath#roots(paths) abort
  return uniq(sort(map(copy(a:paths), 'matchstr(v:val, "^[^.]*")')))
endfunction

" Remember path for the module shown in window winid (from an RtlTree jump).
" With a fifth argument set it is a source tree's: cavim#instpath#known()
" finds the instances it stands for when one is needed.
function! cavim#instpath#remember(winid, bnr, module, path, ...) abort
  call setwinvar(a:winid, 'cavim_inst_path', extend({'bufnr': a:bnr, 'module': a:module, 'path': a:path},
        \ a:0 && a:1 ? {'source': 1} : {}))
endfunction

" What this window shows of module: [] when nobody said or that instance is
" gone, one path, or those to choose from.
function! cavim#instpath#known(uri, module) abort
  let l:known = get(w:, 'cavim_inst_path', {})
  if get(l:known, 'bufnr', -1) != bufnr('%') || get(l:known, 'module', '') !=# a:module
    return []
  endif
  let l:paths = s:check(a:uri, a:module, l:known.path, get(l:known, 'source', 0))
  if empty(l:paths)
    unlet w:cavim_inst_path
  elseif len(l:paths) == 1
    call cavim#instpath#remember(win_getid(), bufnr('%'), a:module, l:paths[0])
  endif
  return l:paths
endfunction

" One of the instances paths of module, remembered for this window; '' when
" cancelled.
function! cavim#instpath#choose(module, paths, prompt) abort
  let l:i = len(a:paths) == 1 ? 0 : cavim#ui#select(a:paths, a:prompt)
  if l:i < 0
    return ''
  endif
  call cavim#instpath#remember(win_getid(), bufnr('%'), a:module, a:paths[l:i])
  return a:paths[l:i]
endfunction

" Whether one of tops could not be elaborated: other designs of the project, and
" library modules that nothing instantiates, say nothing about the instances shown.
function! s:in_doubt(index, tops) abort
  return !empty(filter(copy(a:index.not_elaborated),
        \ 'empty(v:val.path) || index(a:tops, matchstr(v:val.path, "^[^.]*")) >= 0'))
endfunction

" Path of the module instance the cursor is in, or '' (cancelled, unknown: said,
" after "cvpath: " or the arg).
function! cavim#instpath#current(...) abort
  let l:who = a:0 ? a:1 : 'cvpath: '
  let l:module = cavim#instpath#module()
  if l:module ==# ''
    call cavim#ui#warn(l:who . 'the cursor is not inside a module')
    return ''
  endif
  let l:uri = cavim#lsp#buffer_uri()
  let l:prompt = l:module . ' is used %d times; which instance?'
  let l:known = cavim#instpath#known(l:uri, l:module)
  if !empty(l:known)
    return cavim#instpath#choose(l:module, l:known, printf(l:prompt, len(l:known)))
  endif
  let l:idx = cavim#instpath#index(l:uri, l:module)
  if has_key(l:idx, 'error')
    call cavim#ui#warn(l:who . 'no hierarchy for ' . l:module . ' (' . l:idx.error . ')')
    return ''
  endif
  let l:found = cavim#instpath#find(l:uri, l:module, l:idx)
  let l:paths = empty(l:found.paths) ? l:found.others : l:found.paths
  if empty(l:paths)
    call cavim#ui#warn(l:who . 'no instance of ' . l:module . ' in the project'
          \ . (l:found.complete ? '' : '; the hierarchy is incomplete, check the diagnostics')
          \ . cavim#index#from_text(l:idx))
    return ''
  endif
  if empty(l:found.paths)
    call cavim#ui#warn(l:who . l:module . ' is not used in ' . join(l:found.tops, ', ')
          \ . ', only in ' . join(cavim#instpath#roots(l:paths)[:4], ', '))
  elseif !l:found.complete || s:in_doubt(l:idx, l:found.tops + cavim#instpath#roots(l:paths))
    call cavim#ui#warn(l:who . 'the hierarchy is incomplete, ' . l:module . ' may have more instances'
          \ . cavim#index#from_text(l:idx))
  endif
  return cavim#instpath#choose(l:module, l:paths, printf(l:prompt, len(l:paths)))
endfunction

" ---------------------------------------------------------------------------
" Signals (trace, favourites)
" ---------------------------------------------------------------------------

let s:part = '\h[A-Za-z0-9_$]*\%(\[-\=\d\+\%(:-\=\d\+\)\=\]\)*'
let s:name = '^' . s:part . '\%(\.' . s:part . '\)*$'

function! s:ask(uri, path, kind, range) abort
  let l:r = cavim#lsp#execute('lazyverilog.waveSignals', [a:uri, a:path, a:kind, a:range])
  return l:r.ok && type(l:r.result) == v:t_dict ? l:r.result : {'error': '', 'unanswered': 1}
endfunction

" Why there is no signal at line:col of the instance: the generate branch
" around it that this instance does not have, else the text otherwise.
function! s:no_signal(uri, path, name, col, otherwise) abort
  let l:branch = a:col ? get(s:ask(a:uri, a:path, '@branch', printf('%d %d %d', line('.'), a:col, a:col)), 'branch', '') : ''
  return empty(l:branch) ? a:otherwise
        \ : printf('%s is in the generate branch %s, which %s does not have', a:name, l:branch, a:path)
endfunction

" A member behind an index that only the run knows (hw2reg[idx].valid): the signal
" it is part of, before is the text up to the member.
function! s:whole(uri, path, before) abort
  let l:index = '\%(\[[^][]*\]\)*'
  let l:base = matchstr(a:before, '\%(^\|[^.:`[:alnum:]_$]\)\zs\h[A-Za-z0-9_$]*\ze' . l:index
        \ . '\%(\.\h[A-Za-z0-9_$]*' . l:index . '\)*\.\s*$')
  return empty(l:base) || empty(get(s:ask(a:uri, a:path . '.' . l:base, '@local', ''), 'signals', []))
        \ ? '' : ' (try :cvcone ' . l:base . ')'
endfunction

" The signal arg names, or with arg empty the one at the cursor: {'path': full
" path, 'instance': the one of the module around the cursor, 'word': the name
" itself}, {} when there is none (said why) or the choice was cancelled.
" "guess" is set when only its text says that it is a signal.
function! cavim#instpath#signal(arg) abort
  if !empty(a:arg) && a:arg !~# s:name
    call cavim#ui#warn('not a signal name: ' . a:arg)
    return {}
  endif
  " A path from the top, unless the first name is something in this file.
  let l:first = matchstr(a:arg, '^\w*')
  if a:arg =~# '\.' && (index(cavim#config().filetypes, &filetype) < 0 || !search('\C\<' . l:first . '\>', 'nw')
        \ || !empty(filter(copy(get(cavim#index#get(cavim#lsp#buffer_uri(), [l:first]), 'roots', [])),
        \ 'v:val.module_name ==# l:first')))
    return {'path': a:arg, 'instance': '', 'word': matchstr(a:arg, '\w*\ze\%(\[[^.]*\)\=$')}
  endif
  let l:inst = cavim#instpath#current('')
  if empty(l:inst)
    return {}
  endif
  call listener_flush(bufnr('%'))
  let l:uri = cavim#lsp#buffer_uri()
  let l:name = a:arg
  if empty(a:arg)
    " As <cword>: the next word when the cursor is on none.
    let l:line = getline('.')
    let l:col = match(l:line, '[A-Za-z0-9_$]', col('.') - 1)
    if l:col < 0
      call cavim#ui#warn('put the cursor on a signal name')
      return {}
    endif
    let l:start = match(strpart(l:line, 0, l:col), '[A-Za-z0-9_$]*$')
    let l:name = matchstr(l:line, '^' . s:part, l:start)
    let l:word = matchstr(l:name, '^[A-Za-z0-9_$]*')
    " What slang binds there: also in a generate block, a struct member,
    " another instance's signal, or the port of `.port(...)`.
    for l:kind in ['@cursor', '@port']
      let l:r = s:ask(l:uri, l:inst, l:kind, printf('%d %d %d', line('.'), l:col + 1, l:col + 1))
      if !empty(get(l:r, 'signals', []))
        break
      endif
    endfor
    if empty(l:name) || empty(get(l:r, 'signals', [])) && strpart(l:line, 0, l:start) =~# '[.:\\`]\s*$'
      let l:word = matchstr(l:line, '[A-Za-z0-9_$]*', l:start)
      call cavim#ui#warn(s:no_signal(l:uri, l:inst, l:word, l:col + 1, 'no signal at the cursor: ' . l:word
            \ . s:whole(l:uri, l:inst, strpart(l:line, 0, l:start))))
      return {}
    endif
  else
    let l:word = matchstr(a:arg, '\w*\ze\%(\[[^.]*\)\=$')
    let l:r = {}
  endif
  if empty(get(l:r, 'signals', []))
    let l:r = s:ask(l:uri, l:inst . '.' . l:name, '@local', '')
  endif
  if !has_key(l:r, 'error')
    let l:i = len(l:r.signals) == 1 ? 0
          \ : cavim#ui#select(copy(l:r.signals), 'Which one? (one per generate block)')
    return l:i < 0 ? {} : {'path': l:r.signals[l:i], 'instance': l:inst, 'word': l:word}
  elseif has_key(l:r, 'unanswered') || l:name =~# '\.'
    " No elaboration to look it up in, or a path after all.
    return {'path': (l:name =~# '\.' ? '' : l:inst . '.') . l:name, 'instance': l:inst, 'word': l:word, 'guess': 1}
  endif
  call cavim#ui#warn(s:no_signal(l:uri, l:inst, l:word, empty(a:arg) ? l:col + 1 : 0, l:r.error))
  return {}
endfunction

" Copy text to the unnamed register, and to the clipboard when Vim has one.
function! cavim#instpath#copy(text, ...) abort
  call setreg('"', a:text)
  let l:clip = ''
  if has('clipboard')
    try
      call setreg('+', a:text)
      let l:clip = ' and +'
    catch
    endtry
  endif
  call cavim#ui#echo('Copied to "' . l:clip . ': ' . a:text . (a:0 ? a:1 : ''), 'None')
endfunction

" :cvpath; with ! ask again which instance this window shows
function! cavim#instpath#command(...) abort
  if a:0 && a:1
    unlet! w:cavim_inst_path
  endif
  let l:path = cavim#instpath#current()
  if l:path !=# ''
    call cavim#instpath#copy(l:path)
  endif
endfunction

" The instance a row of the source tree stands for: asked when there are
" several, '' when cancelled; the row's own path when slang has none.
function! cavim#instpath#row(path, module) abort
  let l:paths = cavim#instpath#elaborated(
        \ cavim#lsp#buffer_uri(get(b:, 'cavim_rtltree_source_buf', bufnr('%'))), a:module, a:path)
  let l:i = len(l:paths) < 2 ? 0 : cavim#ui#select(l:paths, a:path . ' is in a generate loop or an array; which one?')
  return l:i < 0 ? '' : get(l:paths, l:i, a:path)
endfunction

" Y on an RtlTree row (forward tree only).
function! cavim#instpath#tree_yank() abort
  if index(['lazyverilog.rtlTree', 'lazyverilog.rtlTreeElab'], get(b:, 'cavim_rtltree_command', '')) < 0
    call cavim#ui#warn('Y: instance paths come from the forward tree (:cvtree)')
    return
  endif
  let l:data = get(b:, 'cavim_rtltree_line_data', [])
  let l:idx = line('.') - 1
  if has_key(get(l:data, l:idx, {'guide': 1}), 'guide')
    return
  endif
  let l:path = cavim#instpath#tree_path(l:data, l:idx)
  if b:cavim_rtltree_command ==# 'lazyverilog.rtlTree'
    let l:path = cavim#instpath#row(l:path, l:data[l:idx].name)
    if empty(l:path)
      return
    endif
  endif
  let l:root = get(get(l:data, 3, {}), 'name', '')
  let l:note = get(b:, 'cavim_rtltree_root_is_top', 1) ? '' : '  (relative to the tree root ' . l:root . ', not a top)'
  call cavim#instpath#copy(l:path, l:note)
endfunction

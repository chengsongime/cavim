" Project instance index (review item B1): every instance with its full
" path, parent, module, file and line, parameters, and the module and file
" at each level of its path, from one lazyverilog.instanceIndex request
" instead of a walk that asks for one node's children at a time.
"
" Answers are kept per project and item list until something could change
" them: an edit in any loaded HDL buffer (its changedtick), a write, the
" project's cavim.toml changing (a config switch), or :CvProjectRescan.
" cavim#index#stats() counts requests and answers from the cache.

if exists('g:autoloaded_cavim_index')
  finish
endif
let g:autoloaded_cavim_index = 1

let s:cache = {}
let s:stats = {'requests': 0, 'hits': 0}

function! cavim#index#invalidate() abort
  let s:cache = {}
endfunction

function! cavim#index#stats() abort
  return copy(s:stats)
endfunction

function! cavim#index#reset_stats() abort
  let s:stats = {'requests': 0, 'hits': 0}
endfunction

" What the answer depends on, besides the server's own disk view.
function! s:state(toml) abort
  let l:ticks = []
  for l:b in getbufinfo({'bufloaded': 1})
    if l:b.name =~# '\.\%(sv\|svh\|v\|vh\)$'
      call add(l:ticks, l:b.bufnr . ':' . l:b.changedtick)
    endif
  endfor
  " Two profile switches can fall in the same getftime() second.
  return [l:ticks, empty(a:toml) ? [] : readfile(a:toml, 'b')]
endfunction

" Index of the project uri belongs to, for items (module names, full paths,
" parent:<module>; [] = every instance).  {'error': why} when the server
" cannot answer (no such command, not ready).
"
" A clock gate has thousands of instances, so they come in groups: what one
" statement makes below one chain of modules, with module_name, parent_module,
" file_uri, line, end_line, modules and files (from the root down) said once.
" Instance i of a group has the path parents[in[i]] . '.' . names[i], see
" cavim#index#paths(), and is number at[i] in the order of the hierarchy.
function! cavim#index#groups(uri, items) abort
  return s:ask(a:uri, a:items, 'chains')
endfunction

" Only the paths of the instances of module: a group is what one root has of
" it, or one chain of modules where the source text cannot tell the paths. It
" has module_name, modules and files (the root alone, unless it is such a
" chain) and paths; at when there are several.  Half a second less than all
" about each for a cell with fifty thousand instances.  An older server says all.
function! cavim#index#module(uri, module) abort
  return s:ask(a:uri, [a:module], 'paths')
endfunction

function! s:ask(uri, items, form) abort
  let l:toml = cavim#eda#find_toml(cavim#lsp#fname_from_uri(a:uri))
  " The asking file determines which of two same-named definitions wins.
  let l:key = string([a:form, l:toml, a:uri, sort(copy(a:items))])
  let l:state = s:state(l:toml)
  if has_key(s:cache, l:key) && s:cache[l:key].state ==# l:state
    let s:stats.hits += 1
    return s:cache[l:key].result
  endif
  let s:stats.requests += 1
  let l:res = cavim#lsp#execute('lazyverilog.instanceIndex', [a:uri, join(a:items, "\n"), 'compact', a:form])
  if !l:res.ok
    return {'error': l:res.error}
  endif
  if type(l:res.result) != v:t_dict || !(has_key(l:res.result, 'groups') || has_key(l:res.result, 'instances'))
    return {'error': type(l:res.result) == v:t_dict ? get(l:res.result, 'error', 'no index') : 'no index'}
  endif
  call s:unpack(l:res.result)
  " The server walks each same-named top, but resolves its children
  " against the asking variant. Drop only walks rooted at another copy
  " of the asking top. Keep genuine ambiguities for Connect to reject.
  let l:tops = {}
  for l:root in get(l:res.result, 'roots', [])
    if get(l:root, 'file_uri', '') ==# a:uri
      let l:tops[l:root.module_name] = 1
    endif
  endfor
  if !empty(l:tops)
    call filter(l:res.result.groups, {_, v -> !has_key(l:tops, v.modules[0]) || v.files[0] ==# a:uri})
  endif
  " Bound memory when browsing many paths in a large design.
  if len(s:cache) >= 32
    call cavim#index#invalidate()
  endif
  " An answer without a file that is still being parsed, or while changed files
  " are read again, is for now only.
  if !get(l:res.result, 'parsing', 0) && !get(l:res.result, 'indexing', 0)
    let s:cache[l:key] = {'state': l:state, 'result': l:res.result}
  endif
  return l:res.result
endfunction

" What the groups below one chain of modules have in common, and a name that all
" instances of a group have, said once by the server: decoding and copying them
" is most of the wait for a cell with tens of thousands of instances.  The lists
" of a chain are the same ones in all of its groups.  An older server says it in
" every group, or gives every instance in full: each is a group of its own then.
function! s:unpack(data) abort
  if has_key(a:data, 'groups') && !has_key(a:data, 'uris')
    call map(a:data.groups, 'extend(v:val, {"paths": split(v:val.paths, "\n")})')
    return
  elseif has_key(a:data, 'groups')
    let l:uris = remove(a:data, 'uris')
    let l:chained = has_key(a:data, 'chains')
    let l:chains = l:chained ? remove(a:data, 'chains') : a:data.groups
    for l:c in l:chains
      call map(l:c.files, 'l:uris[v:val]')
      let l:c.file_uri = l:c.files[-1]
    endfor
    if l:chained
      call map(a:data.groups, 'extend(v:val, l:chains[remove(v:val, "chain")])')
      for l:g in filter(copy(a:data.groups), 'has_key(v:val, "name")')
        let l:g.names = repeat([remove(l:g, 'name')], len(l:g.in))
      endfor
    endif
    return
  endif
  let l:entries = remove(a:data, 'instances')
  let a:data.parents = map(copy(l:entries), 'v:val.parent_path')
  let a:data.groups = map(l:entries, 'extend(v:val, {"names": [v:val.inst_name], "in": [v:key], "at": [v:key]})')
endfunction

" The tops the server could not elaborate (an error in the design, a limit) and
" answered from the source text, where generate loops are not counted and
" every branch is there.  '' when there are none, else '; ' and why.
function! cavim#index#from_text(index) abort
  let l:tops = get(a:index, 'not_elaborated', [])
  if empty(l:tops)
    return ''
  endif
  return '; not elaborated, read from the source text: '
        \ . join(map(copy(l:tops[:1]), '(empty(v:val.path) ? "the design" : v:val.path) . ": " . v:val.reason'), '; ')
        \ . (len(l:tops) > 2 ? printf('; %d more', len(l:tops) - 2) : '')
endfunction

" The paths of the instances of group in index, in the order of the hierarchy.
function! cavim#index#paths(index, group) abort
  if has_key(a:group, 'paths')
    return copy(a:group.paths)
  endif
  let [l:parents, l:in] = [a:index.parents, a:group.in]
  return map(copy(a:group.names), 'l:parents[l:in[v:key]] . "." . v:val')
endfunction

" What make(group) gives for the instances of groups (a list per group), in
" the order of the hierarchy.
function! s:in_order(groups, make) abort
  if len(a:groups) <= 1
    return empty(a:groups) ? [] : a:make(a:groups[0])
  endif
  " Most often one group comes after the other, as those of several tops do.
  if empty(filter(copy(a:groups), 'v:val.at[-1] - v:val.at[0] + 1 != len(v:val.at)'))
    let l:out = []
    for l:g in sort(copy(a:groups), {a, b -> a.at[0] - b.at[0]})
      call extend(l:out, a:make(l:g))
    endfor
    return l:out
  endif
  let l:out = repeat([v:null], max(map(copy(a:groups), 'v:val.at[-1]')) + 1)
  for l:g in a:groups
    for [l:i, l:v] in items(a:make(l:g))
      let l:out[l:g.at[l:i]] = l:v
    endfor
  endfor
  return filter(l:out, 'v:val isnot v:null')
endfunction

function! cavim#index#ordered_paths(index, groups) abort
  return s:in_order(a:groups, function('cavim#index#paths', [a:index]))
endfunction

" With the path of the parent of each: [path, parent].  An answer of
" cavim#index#module() does not say the parents: '' then.
function! cavim#index#ordered_pairs(index, groups) abort
  return s:in_order(a:groups, function('s:pairs', [a:index]))
endfunction

function! s:pairs(index, group) abort
  let l:in = get(a:group, 'in', [])
  return map(cavim#index#paths(a:index, a:group),
        \ empty(l:in) ? '[v:val, ""]' : '[v:val, a:index.parents[l:in[v:key]]]')
endfunction

" The same answer with one entry per instance in `instances`: the fields of
" its group, inst_name, parent_path and hierarchical_path.
function! cavim#index#get(uri, items) abort
  let l:idx = cavim#index#groups(a:uri, a:items)
  if !has_key(l:idx, 'error') && !has_key(l:idx, 'instances')
    " Kept with the answer.
    let l:idx.instances = s:in_order(l:idx.groups, function('s:entries', [l:idx]))
  endif
  return l:idx
endfunction

function! s:entries(index, group) abort
  let [l:g, l:parents] = [a:group, a:index.parents]
  let l:common = filter(copy(l:g), 'index(["names", "in", "at"], v:key) < 0')
  return map(cavim#index#paths(a:index, l:g), 'extend({"inst_name": l:g.names[v:key],'
        \ . ' "parent_path": l:parents[l:g.in[v:key]], "hierarchical_path": v:val}, l:common)')
endfunction

augroup cavim_index
  autocmd!
  autocmd BufWritePost,FileChangedShellPost *.sv,*.svh,*.v,*.vh,cavim.toml,lazyverilog.toml call cavim#index#invalidate()
augroup END

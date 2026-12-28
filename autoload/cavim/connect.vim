" :CvConnect <module1> <module2> — connect an output port of module1 instances
" to an input port of module2 instances through the hierarchy.
"
" Port of the Neovim plugin's connect flow.  The interactive pickers are
" command-line based (inputlist / input with completion); all requests are
" synchronous, so the flow is a plain sequence instead of nested callbacks.

if exists('g:autoloaded_cavim_connect')
  finish
endif
let g:autoloaded_cavim_connect = 1

" :CvConnect <from> <to>   each a module name or a full path with the port
"                        (top.u_core.u_fifo.o_full)
" :CvConnect <to>          from the port connection under the cursor, inside
" :CvConnect               an instance (review item 44); <to> is asked for.
function! cavim#connect#command(argstr) abort
  let l:args = filter(split(a:argstr), '!empty(v:val)')
  if len(l:args) > 2
    call cavim#ui#error('Usage: :CvConnect [<module1>|<path.port>] <module2>|<path.port>')
    return
  endif
  if len(l:args) == 2
    call cavim#connect#start(l:args[0], l:args[1])
    return
  endif
  let l:from = s:cursor_port()[0]
  if empty(l:args) && empty(l:from)
    call cavim#ui#error('Connect: put the cursor on the .port(...) of the source; it is not on a .port(...) connection')
    return
  endif
  let l:to = len(l:args) == 1 ? l:args[0]
        \ : cavim#ui#input('Connect .' . l:from . ' to (module, or full path.port): ')
  if empty(l:to)
    call s:cancelled()
    return
  endif
  call cavim#connect#start('', l:to)
endfunction

" The port whose `.port(...)` the cursor is on, and the column of its dot; ['', -1]
" for none.  Require the cursor on the named port or its argument.  Never pick a
" neighbouring connection, a trailing comment or a parameter override.
function! s:cursor_port() abort
  let l:line = getline('.')
  let l:col = col('.') - 1
  let l:start = 0
  while 1
    let l:m = matchstrpos(l:line, '\.\h[a-zA-Z0-9_$]*\s*(', l:start)
    if l:m[1] < 0 || l:m[1] > l:col
      return ['', -1]
    endif
    let l:start = l:m[2]
    if strpart(l:line, 0, l:m[1]) =~# '//' || synIDattr(synID(line('.'), l:m[1] + 1, 1), 'name') =~? 'comment\|string'
      return ['', -1]
    endif
    if l:col < l:start || strpart(l:line, l:start, l:col - l:start) !~# ')'
      return [matchstr(l:m[0], '^\.\zs\S\+\ze\s*('), l:m[1]]
    endif
  endwhile
endfunction

" One end of the connection from the index: {'inst', 'module', 'port'}
" ('' port: asked later), or {} after saying why (or the user cancelled).
" spec: a module name, path.port, or '' for the instance under the cursor.
function! s:resolve_end(ctx, which) abort
  let [l:spec, l:idx] = [a:ctx.specs[a:which], a:ctx.idx]
  if empty(l:spec)
    let l:mod = cavim#instpath#cursor_module()
    let l:lnum = line('.')
    let l:uri = cavim#lsp#buffer_uri()
    let l:here = filter(copy(l:idx.instances), {_, v -> v.parent_module ==# l:mod
          \ && v.file_uri ==# l:uri && v.line <= l:lnum && l:lnum <= get(v, 'end_line', v.line)})
    if empty(l:mod) || empty(l:here)
      call cavim#ui#error('Connect: the cursor is not inside an instance'
            \ . (empty(l:mod) ? '' : ' of module ' . l:mod))
      return {}
    endif
    let [l:port, l:at] = s:cursor_port()
    if !empty(l:port)
      " Multiple instantiations may share a line. Only consider the
      " statement containing the cursor, after its instance name.
      let l:prefix = join(getline(l:here[0].line, l:lnum - 1) + [strpart(getline('.'), 0, l:at)], ' ')
      let l:stmt = matchstr(l:prefix, '[^;]*$')
      call filter(l:here, {_, v -> l:stmt =~# '\<' . escape(v.inst_name, '\$') . '\>\s*('})
      if empty(l:here)
        call cavim#ui#error('Connect: no instance before this port')
        return {}
      endif
    endif
    if empty(l:port)
      call cavim#ui#error('Connect: the cursor is not on a .port(...) connection of '
            \ . l:here[0].inst_name)
      return {}
    endif
    let l:inst = s:choose(l:here, l:here[0].module_name, a:ctx, a:which)
    return empty(l:inst) || has_key(l:inst, 'back') ? l:inst
          \ : {'inst': l:inst, 'module': l:inst.module_name, 'port': l:port}
  elseif l:spec =~# '\.'
    let l:path = matchstr(l:spec, '^.*\ze\.')
    let l:found = s:named(l:spec, l:idx)
    if empty(l:found)
      call cavim#ui#error("Connect: no instance '" . l:path . "'"
            \ . (empty(s:unresolved) ? '' : '; ' . s:unresolved_summary()))
      return {}
    endif
    if len(l:found) != 1 && !get(l:found[0], 'requires_elaboration', 0)
      call cavim#ui#error("Connect: ambiguous instance '" . l:path . "'")
      return {}
    endif
    let l:inst = len(l:found) == 1 ? get(s:connectable(s:same_top(l:found, a:ctx, a:which), a:ctx, a:which), 0, {})
          \ : s:choose(l:found, l:found[0].module_name, a:ctx, a:which)
    return empty(l:inst) || has_key(l:inst, 'back') ? l:inst
          \ : {'inst': l:inst, 'module': l:inst.module_name, 'port': matchstr(l:spec, '[^.]*$')}
  endif
  let l:inst = s:choose(a:which ? s:others(a:ctx, 0) : s:named(l:spec, l:idx), l:spec, a:ctx, a:which)
  return empty(l:inst) || has_key(l:inst, 'back') ? l:inst : {'inst': l:inst, 'module': l:spec, 'port': ''}
endfunction

" The index entries a module name or path.port stands for.
function! s:named(spec, idx) abort
  if a:spec !~# '\.'
    return filter(copy(a:idx.instances), 'v:val.module_name ==# a:spec')
  endif
  let l:path = matchstr(a:spec, '^.*\ze\.')
  let l:found = filter(copy(a:idx.instances), 'v:val.hierarchical_path ==# l:path')
  " A path as the source view writes it (no generate block names or array
  " indices) names generated instances.
  return !empty(l:found) ? l:found : filter(copy(a:idx.instances), {_, v -> get(v, 'requires_elaboration', 0)
        \ && cavim#connect#source_path(v) ==# l:path})
endfunction

" The entries below the tops; all of them when none is.
function! s:below(tops, entries) abort
  let l:in = empty(a:tops) ? [] : filter(copy(a:entries), 'index(a:tops, ' . s:TOP . ') >= 0')
  return empty(l:in) ? a:entries : l:in
endfunction

" [design].top when it is a top of the index.
function! s:tops(uri, idx) abort
  let l:toml = cavim#eda#find_toml(cavim#lsp#fname_from_uri(a:uri))
  let l:roots = map(copy(get(a:idx, 'roots', [])), 'v:val.module_name')
  return empty(l:toml) ? [] : filter([cavim#eda#read_design(l:toml).top], 'index(l:roots, v:val) >= 0')
endfunction

" Two instances can be wired when the way from their common parent to each is
" made of plain instances: the edit is one of that parent's text then, also
" when the parent itself is generated.  Instances with the same scope can
" have such a parent; '' never has one.
" Expressions for map() and filter(), without patterns: there can be 300,000
" instances of one module, most of them elements of an array (s:WHOLE: not one).
let s:TOP = 'v:val.modules[0]'
let s:WHOLE = 'stridx(v:val.inst_name, "[") < 0 || !get(v:val, "requires_elaboration", 0)'
let s:SCOPE = '!get(v:val, "requires_elaboration", 0) ? ' . s:TOP
      \ . ' : !get(v:val, "elaborated", 0) ? s:text_scope(v:val) : stridx(v:val.inst_name, ".") >= 0 ? ""'
      \ . ' : strpart(v:val.hierarchical_path, 0, stridx(v:val.hierarchical_path . ".", ".", strridx(v:val.hierarchical_path, "[")))'

" Below a top that could not be elaborated the paths do not show the generate
" blocks: s:generated has the instances in them, for each module on the way.
function! s:text_scope(entry) abort
  if has_key(get(s:generated, a:entry.parent_module, {}), a:entry.inst_name)
    return ''
  elseif !has_key(s:text_scopes, a:entry.parent_path)
    let l:parts = split(a:entry.parent_path, '\.')
    let l:n = len(l:parts) - 1
    while l:n > 0 && !has_key(get(s:generated, a:entry.modules[l:n - 1], {}), l:parts[l:n])
      let l:n -= 1
    endwhile
    let s:text_scopes[a:entry.parent_path] = join(l:parts[: l:n], '.')
  endif
  return s:text_scopes[a:entry.parent_path]
endfunction

function! s:learn_generated(ctx, entries) abort
  let l:paths = {}
  let l:modules = {}
  for l:entry in filter(copy(a:entries), 'get(v:val, "requires_elaboration", 0) && !get(v:val, "elaborated", 0)')
    if !has_key(l:paths, l:entry.parent_path)
      let l:paths[l:entry.parent_path] = 1
      for l:module in l:entry.modules
        if !has_key(s:generated, l:module)
          let l:modules[l:module] = 1
        endif
      endfor
    endif
  endfor
  if empty(l:modules)
    return
  endif
  let l:res = s:exec('lazyverilog.generatedInstances', [a:ctx.uri, join(sort(keys(l:modules)), "\n")])
  for [l:module, l:names] in items(l:res.ok && type(l:res.result) == v:t_dict ? l:res.result : {})
    let s:generated[l:module] = {}
    for l:name in l:names
      let s:generated[l:module][l:name] = 1
    endfor
  endfor
endfunction

" The values an expression has for the entries, as keys; '' is none.
function! s:values(entries, expr) abort
  let l:out = {}
  for l:value in uniq(sort(map(copy(a:entries), a:expr)))
    if !empty(l:value)
      let l:out[l:value] = 1
    endif
  endfor
  return l:out
endfunction

" What an end can be connected to: the source, or every candidate for the
" destination while there is none.  Not to be changed.
function! s:others(ctx, which) abort
  if a:which
    return [a:ctx.ends[0].inst]
  elseif !has_key(a:ctx, 'candidates')
    let a:ctx.candidates = s:named(a:ctx.specs[1], a:ctx.idx)
  endif
  return a:ctx.candidates
endfunction

" The matches that have something to connect to below their own top; when
" there is none, says so before anything is asked.
function! s:same_top(matches, ctx, which) abort
  let l:others = s:others(a:ctx, a:which)
  let l:tops = s:values(l:others, s:TOP)
  let l:out = empty(l:others) ? a:matches : filter(copy(a:matches), 'has_key(l:tops, ' . s:TOP . ')')
  if empty(l:out)
    let l:sides = []
    for l:entries in [a:matches, l:others]
      let l:names = sort(keys(s:values(l:entries, s:TOP)))
      call add(l:sides, (len(l:entries) == 1 ? l:entries[0].hierarchical_path : l:entries[0].module_name)
            \ . ' (below ' . join(l:names[: 2], ', ') . (len(l:names) > 3 ? printf(', %d more', len(l:names) - 3) : '') . ')')
    endfor
    call cavim#ui#error('Connect: ' . join(l:sides, ' and ') . ' have no top in common'
          \ . (empty(s:unresolved) ? '' : ' (search incomplete)'))
  endif
  return l:out
endfunction

" The matches that can be connected as far as generate blocks and arrays go.
function! s:connectable(matches, ctx, which) abort
  let l:others = s:others(a:ctx, a:which)
  if empty(a:matches) || empty(l:others)
    return a:matches
  endif
  call s:learn_generated(a:ctx, a:matches + l:others)
  let l:scopes = s:values(filter(copy(l:others), s:WHOLE), s:SCOPE)
  let l:out = filter(filter(copy(a:matches), s:WHOLE), 'has_key(l:scopes, ' . s:SCOPE . ')')
  if empty(l:out)
    call s:refuse_generated(filter(a:matches + l:others, 'get(v:val, "requires_elaboration", 0)')[0])
  endif
  return l:out
endfunction

function! s:refuse_generated(entry) abort
  call cavim#ui#error('Connect: ' . a:entry.hierarchical_path . ' is generated or arrayed. Inspect :CvTreeElab before editing shared source.'
        \ . "\nThe two ends have no common parent from which both are plain instances (no generate block or array between).")
endfunction

" The parent of both ends and its module when one of them is generated, [] for
" paths that the text has too, 0 after saying why they cannot be connected.
" What is on the way is remembered for the names and files of the route.
function! s:common_parent(ctx) abort
  let l:ends = map(copy(a:ctx.ends), 'v:val.inst')
  let l:generated = filter(copy(l:ends), 'get(v:val, "requires_elaboration", 0)')
  if empty(l:generated)
    return []
  endif
  let [l:lca, l:a, l:b] = s:lca_len(l:ends[0].hierarchical_path, l:ends[1].hierarchical_path)
  let l:paths = {}
  for l:parts in [l:a, l:b]
    for l:n in range(max([l:lca, 1]), len(l:parts))
      let l:paths[s:join_path(l:parts, l:n)] = l:n
    endfor
  endfor
  let l:idx = cavim#index#get(a:ctx.uri, sort(keys(l:paths)))
  let l:known = {}
  for l:e in get(l:idx, 'instances', [])
    let l:known[l:e.hierarchical_path] = l:e
  endfor
  let l:top = s:join_path(l:a, l:lca)
  if l:lca == 1
    let l:known[l:top] = {'module_name': l:ends[0].modules[0]}
  endif
  for [l:path, l:n] in items(l:paths)
    if !l:lca || !has_key(l:known, l:path) || (l:n > l:lca && l:path =~# '\[[^.]*$')
      call s:refuse_generated(l:generated[0])
      return 0
    endif
    let a:ctx.p2m[l:path] = l:known[l:path].module_name
    if l:n > l:lca
      let s:path_file[l:path] = l:known[l:path].file_uri
    endif
  endfor
  return [l:top, l:known[l:top].module_name]
endfunction

" An index entry's path as the source view writes it: its parent instance
" and its own name, without generate block names and array indices.
function! cavim#connect#source_path(entry) abort
  let l:name = substitute(matchstr(a:entry.inst_name, '[^.]*$'), '\[.*', '', '')
  return (empty(get(a:entry, 'parent_path', '')) ? '' : a:entry.parent_path . '.') . l:name
endfunction

" An instance among matches: the only one, when the index is complete, is
" taken without asking; otherwise a picker (its title says when the search
" was incomplete, review items A2, B1).
function! s:choose(matches, module, ctx, which) abort
  " Both ends before the first menu: a path is looked up on its own.
  let l:absent = empty(a:matches) ? a:module
        \ : !a:which && a:ctx.specs[1] !~# '\.' && empty(s:others(a:ctx, 0)) ? a:ctx.specs[1] : ''
  if !empty(l:absent)
    call cavim#ui#error("Connect: no instances of '" . l:absent . "' found"
          \ . (empty(s:unresolved) ? '' : '; ' . s:unresolved_summary()))
    return {}
  endif
  let l:below = s:same_top(a:matches, a:ctx, a:which)
  if !a:which && a:ctx.specs[1] !~# '\.'
    let l:below = s:below(a:ctx.tops, l:below)
  endif
  if empty(l:below)
    return {}
  endif
  let l:matches = s:connectable(l:below, a:ctx, a:which)
  if empty(l:matches)
    return {}
  endif
  let l:hidden = len(l:below) - len(l:matches)
  if len(l:matches) == 1 && (get(a:ctx.idx, 'complete', 0)
        \ || (index(a:ctx.tops, l:matches[0].modules[0]) >= 0 && empty(s:unresolved) && !get(a:ctx.idx, 'parsing', 0)))
    call cavim#ui#echo('Connect: ' . (a:which ? 'destination ' : 'source ') . l:matches[0].hierarchical_path
          \ . ' (the only ' . a:module . ' instance' . (len(l:below) < len(a:matches) ? ' below ' . l:matches[0].modules[0] : '') . (l:hidden ? printf(' that can be connected, %d other(s) cannot', l:hidden) : '') . ')', 'None')
    return l:matches[0]
  endif
  let l:notes = (len(l:below) < len(a:matches) ? [printf('%d below other tops not listed', len(a:matches) - len(l:below))] : [])
        \ + (l:hidden ? [printf('%d other(s) cannot be connected', l:hidden)] : [])
  return s:pick_match(l:matches, a:module, join(l:notes, ', '))
endfunction

" Fill path_to_module and s:path_file for every level of an index entry.
function! s:remember_index(entry, path_to_module) abort
  let l:parts = split(a:entry.hierarchical_path, '\.')
  let l:mods = get(a:entry, 'modules', [])
  let l:files = get(a:entry, 'files', [])
  for l:i in range(min([len(l:parts), len(l:mods)]))
    let l:p = join(l:parts[: l:i], '.')
    let a:path_to_module[l:p] = l:mods[l:i]
    if l:i < len(l:files)
      let s:path_file[l:p] = l:files[l:i]
    endif
  endfor
endfunction

" ---------------------------------------------------------------------------
" Path helpers (hierarchical paths are dot-separated)
" ---------------------------------------------------------------------------

function! s:split_path(path) abort
  return empty(a:path) ? [] : split(a:path, '\.')
endfunction

function! s:join_path(parts, count) abort
  return join(a:parts[0 : a:count - 1], '.')
endfunction

" Returns [lca_len, src_parts, dst_parts]: how many levels the modules around
" the two instances share, as the server counts it.  The instances themselves
" do not count: one connected to itself, or to a child of its own, still
" meets in the module that holds it.
function! s:lca_len(path_a, path_b) abort
  let l:a = s:split_path(a:path_a)
  let l:b = s:split_path(a:path_b)
  let l:n = min([len(l:a), len(l:b)]) - 1
  let l:i = 0
  while l:i < l:n && l:a[l:i] ==# l:b[l:i]
    let l:i += 1
  endwhile
  return [l:i, l:a, l:b]
endfunction

" Returns [source_up, dest_down] lists of boundary hierarchical paths.
function! s:boundary_paths(source_path, dest_path) abort
  let [l:lca, l:src, l:dst] = s:lca_len(a:source_path, a:dest_path)
  let l:source_up = []
  for l:n in range(len(l:src) - 1, l:lca + 1, -1)
    call add(l:source_up, s:join_path(l:src, l:n))
  endfor
  let l:dest_down = []
  for l:n in range(l:lca + 1, len(l:dst) - 1)
    call add(l:dest_down, s:join_path(l:dst, l:n))
  endfor
  return [l:source_up, l:dest_down]
endfunction

" ---------------------------------------------------------------------------
" Connect info helpers
" ---------------------------------------------------------------------------

function! s:path_to_module_map(mods) abort
  let l:map = {}
  for [l:module_name, l:mod] in items(a:mods)
    for l:inst in get(l:mod, 'instances', [])
      if !empty(get(l:inst, 'hierarchical_path', ''))
        let l:map[l:inst.hierarchical_path] = l:module_name
      endif
    endfor
  endfor
  return l:map
endfunction

function! s:remember(nodes, path_to_module) abort
  for l:node in a:nodes
    if !empty(get(l:node, 'hierarchical_path', ''))
          \ && !empty(get(l:node, 'module_name', ''))
      let a:path_to_module[l:node.hierarchical_path] = l:node.module_name
    endif
    if !empty(get(l:node, 'hierarchical_path', '')) && !empty(get(l:node, 'file_uri', ''))
      let s:path_file[l:node.hierarchical_path] = l:node.file_uri
    endif
  endfor
endfunction

" Hierarchical path -> URI of the file holding that instance's text (the
" parent module's file), filled while the hierarchy is walked.
let s:path_file = {}
" Step state for the pickers (E2): whether < Back is offered, the earlier
" choice to start on, and whether the step asked the user at all.
let s:BACK = '< Back'
let s:step_back = 0
let s:step_prev = ''
let s:step_asked = 0
" Names the user typed, by route, for the session: {route: {slot@role: name}}.
let s:route_names = {}
" Per :cvconnect: children answers by path, and branches the server could not
" expand (path -> reason).
let s:children_cache = {}
let s:unresolved = {}
let s:warned = 0
let s:uri = ''

" Server command; tests replace it through g:Cavim_connect_execute.
function! s:exec(cmd, args) abort
  if exists('g:Cavim_connect_execute')
    return call(g:Cavim_connect_execute, [a:cmd, a:args])
  endif
  return cavim#lsp#execute(a:cmd, a:args)
endfunction

" Files the connection edits: the file of every instance on both routes,
" from the source and destination up to the common root.
function! s:route_files(path1, path2) abort
  let l:uris = []
  for l:path in [a:path1, a:path2]
    let l:parts = split(l:path, '\.')
    for l:n in range(len(l:parts), 1, -1)
      let l:uri = get(s:path_file, join(l:parts[: l:n - 1], '.'), '')
      if !empty(l:uri) && index(l:uris, l:uri) < 0
        call add(l:uris, l:uri)
      endif
    endfor
  endfor
  return l:uris
endfunction

" The server builds edits for files it has open from their text, and for
" closed files from its index, which can miss pieces (a new pass-through
" port on a module header, review item 37).  Load every file on the route so
" the server gets it through didOpen.  Returns 1 when all are attached.
function! cavim#connect#open_route_files(uris) abort
  let l:pending = []
  let l:fresh = []
  for l:uri in a:uris
    let l:fname = cavim#lsp#fname_from_uri(l:uri)
    if !filereadable(l:fname)
      continue
    endif
    let l:bnr = bufadd(l:fname)
    if !bufloaded(l:bnr)
      " Opened now: the server parses it after didOpen, and until then its
      " modules are missing from the index ("module 'core' not found" on a
      " slower machine).  Wait for its first diagnostics (patch lsp/0003).
      call add(l:fresh, [l:bnr, getbufvar(l:bnr, 'LspDiagsSeq', 0)])
      " silent!: a swap file is error E325, which would end the command here.
      " When it is of a running Vim, cavim#lsp#apply_workspace_edit() asks.
      silent! call bufload(l:bnr)
    endif
    call add(l:pending, l:bnr)
  endfor
  for l:i in range(55)
    call filter(l:pending, '!cavim#lsp#is_attached(v:val)')
    call filter(l:fresh, 'getbufvar(v:val[0], "LspDiagsSeq", 0) == v:val[1]')
    if empty(l:pending) && empty(l:fresh)
      return 1
    endif
    call cavim#lsp#pause(l:i, 100)
  endfor
  return empty(l:pending)
endfunction

" Whether a preview item is about file fname.  Two files of a route can have
" the same name in different directories; an older server sends only that.
function! s:item_in_file(item, fname) abort
  if !empty(get(a:item, 'uri', ''))
    return fnamemodify(cavim#lsp#fname_from_uri(a:item.uri), ':p') ==# fnamemodify(a:fname, ':p')
  endif
  return fnamemodify(get(a:item, 'file', ''), ':t') ==# fnamemodify(a:fname, ':t')
endfunction

" The pattern for a connection of net to the last name of path (u_a.u_s.reg).  An escaped
" port is there without its backslash and can have dots: any of them can stand before it.
function! s:connection_pattern(path, net) abort
  let l:parts = split(a:path, '\.', 1)
  let l:ports = []
  for l:n in range(1, len(l:parts) - 1)
    let l:port = join(l:parts[l:n :], '.')
    call add(l:ports, escape(trim(cavim#names#text(l:port)), '\^$.*[]~') . (cavim#names#is_plain(l:port) ? '' : '\s'))
  endfor
  return '\.\s*\%(' . join(l:ports, '\|') . '\)\s*(\s*' . escape(a:net, '\^$.*[]~') . '\s*)'
endfunction

" Preview items that the edit does not carry out: the file each item names
" must, after the edit, contain what the item describes.  Items with an
" unknown wording only require that their file is edited.
function! s:missing_edits(preview, edit) abort
  let l:changes = {}
  if type(a:edit) == v:t_dict && type(get(a:edit, 'changes', 0)) == v:t_dict
    let l:changes = a:edit.changes
  endif
  let l:after = {}
  for [l:uri, l:edits] in items(l:changes)
    let l:fname = cavim#lsp#fname_from_uri(l:uri)
    let l:bnr = cavim#lsp#file_bufnr(fnamemodify(l:fname, ':p'))
    let l:lines = l:bnr > 0 && bufloaded(l:bnr) ? getbufline(l:bnr, 1, '$')
          \ : cavim#lsp#file_lines(l:fname)
    let l:after[l:uri] = join(cavim#lsp#apply_text_edits_to_lines(l:lines, l:edits), "\n")
  endfor
  let l:missing = []
  for l:item in get(a:preview, 'edits', [])
    let l:file = get(l:item, 'file', '')
    let l:desc = get(l:item, 'description', '')
    let l:texts = []
    for [l:uri, l:text] in items(l:after)
      if s:item_in_file(l:item, cavim#lsp#fname_from_uri(l:uri))
        call add(l:texts, l:text)
      endif
    endfor
    let l:m = matchlist(l:desc, '\C^connect \(\S*\.\S\+\)(\(\k\+\|\\\S\+ \))')
    if !empty(l:m)
      let l:pat = s:connection_pattern(l:m[1], l:m[2])
    else
      " A declaration as it reads, whatever its type holds: `[(A * B)-1:0]`.
      let l:m = matchlist(l:desc, '\C^\%(add \(\%(input\|output\|inout\)\>.*\) to \k\+\%( for \S\+\)\=\|declare \(.*\) in \k\+\)$')
      if !empty(l:m)
        let l:pat = '\V' . substitute(escape(l:m[1] . l:m[2], '\'), '\s\+', '\\s\\+', 'g')
              \ . (empty(l:m[2]) ? '\%(\k\)\@!' : '\s\*;')
      else
        " A tap: `assign <port> = <signal>;` beside the kept connection.
        let l:m = matchlist(l:desc, '\C^assign \(\k\+\) = ')
        let l:pat = empty(l:m) ? '' : '\<assign\s\+' . l:m[1] . '\s*='
      endif
    endif
    if empty(l:texts) || (!empty(l:pat) && empty(filter(copy(l:texts), 'v:val =~# l:pat')))
      call add(l:missing, l:file . ': ' . l:desc)
    endif
  endfor
  return l:missing
endfunction

function! s:cmp_path(a, b) abort
  let l:x = get(a:a, 'hierarchical_path', '')
  let l:y = get(a:b, 'hierarchical_path', '')
  return l:x ==# l:y ? 0 : (l:x <# l:y ? -1 : 1)
endfunction

" Walk the lazy hierarchy from roots, collecting non-root instances whose
" module type matches target_module.  Returns the selected node dict or {}.
function! s:select_instance(uri, roots, target_module, path_to_module) abort
  if empty(a:roots)
    call cavim#ui#error('Connect: no hierarchy roots found')
    return {}
  endif
  let l:queue = copy(a:roots)
  let l:qi = 0
  let l:seen = {}
  let l:matches = []
  let l:max_nodes = 10000
  let l:visited = 0
  while l:qi < len(l:queue)
    if l:visited >= l:max_nodes
      call cavim#ui#warn('Connect: stopped hierarchy search after ' . l:max_nodes
            \ . ' nodes; narrow the project/filelist')
      return {}
    endif
    let l:node = l:queue[l:qi]
    let l:qi += 1
    let l:path = get(l:node, 'hierarchical_path', '')
    if empty(l:path) || has_key(l:seen, l:path)
      continue
    endif
    let l:seen[l:path] = 1
    let l:visited += 1
    call s:remember([l:node], a:path_to_module)
    if !get(l:node, 'root', 0) && get(l:node, 'module_name', '') ==# a:target_module
      call add(l:matches, l:node)
      continue
    endif
    " Children are asked once per :cvconnect (the second search reuses them).
    if has_key(s:children_cache, l:path)
      let l:children = s:children_cache[l:path]
    else
      let l:res = s:exec('lazyverilog.connectHierarchyChildren', [a:uri, l:path])
      if !l:res.ok
        " The request itself failed (server gone, timeout): stop.
        call cavim#ui#error('Connect hierarchy: ' . l:res.error)
        return {}
      endif
      if type(l:res.result) != v:t_dict || has_key(l:res.result, 'error')
        " One branch the server cannot expand (a module missing from the
        " sources, often in a generate branch that is off) does not end the
        " search: note it with the reason and go on (review item A2).
        let l:err = type(l:res.result) == v:t_dict ? l:res.result.error : 'no data'
        let l:reason = type(l:err) == v:t_string ? l:err : string(l:err)
        if !has_key(s:unresolved, l:path)
          let s:unresolved[l:path] = l:reason
        endif
        let s:children_cache[l:path] = []
        continue
      endif
      let l:children = get(l:res.result, 'children', [])
      let l:children = type(l:children) == v:t_list ? l:children : []
      let s:children_cache[l:path] = l:children
    endif
    call s:remember(l:children, a:path_to_module)
    for l:child in l:children
      if !empty(get(l:child, 'hierarchical_path', ''))
            \ && !has_key(l:seen, l:child.hierarchical_path)
        call add(l:queue, l:child)
      endif
    endfor
  endwhile
  if empty(l:matches)
    call cavim#ui#error("Connect: no instances of '" . a:target_module . "' found"
          \ . (empty(s:unresolved) ? '' : '; ' . s:unresolved_summary()))
    return {}
  endif
  return s:pick_match(l:matches, a:target_module, '')
endfunction

function! s:pick_match(matches, target_module, note) abort
  let l:matches = sort(copy(a:matches), function('s:cmp_path'))
  let l:labels = []
  for l:m in l:matches
    call add(l:labels, get(l:m, 'inst_name', '') . '  (' . get(l:m, 'hierarchical_path', '') . ')')
  endfor
  " With branches left unexpanded the list may be short: never take a single
  " match as the only one; the title says so.
  let l:title = 'Select ' . a:target_module . ' instance' . (empty(a:note) ? '' : ' (' . a:note . ')') . ':'
  if !empty(s:unresolved)
    " Said once per command: by start() for what the index does not have.
    if !s:warned
      call cavim#ui#warn('Connect: ' . s:unresolved_summary())
      let s:warned = 1
    endif
    let l:title = 'Select ' . a:target_module . ' instance (search incomplete, '
          \ . len(s:unresolved) . ' branch(es) not expanded' . (empty(a:note) ? '' : '; ' . a:note) . '):'
  endif
  " A step shown again starts on the earlier choice; < Back returns to the
  " step before (E2).
  let l:cur = index(map(copy(l:matches), 'get(v:val, "hierarchical_path", "")'), s:step_prev)
  if s:step_back
    call add(l:labels, s:BACK)
  endif
  let s:step_asked = 1
  let l:idx = cavim#ui#select(l:labels, l:title, '%s', max([l:cur, 0]))
  if l:idx < 0
    call s:cancelled()
    return {}
  endif
  if l:idx >= len(l:matches)
    return {'back': 1}
  endif
  return l:matches[l:idx]
endfunction

" `N branch(es) not expanded: path: reason; ...`: the first three reasons, in
" path order, each once with the first path it holds for.
function! s:unresolved_summary() abort
  let l:paths = sort(keys(s:unresolved))
  let l:by_reason = {}
  let l:reasons = []
  for l:path in l:paths
    let l:reason = s:unresolved[l:path]
    if !has_key(l:by_reason, l:reason)
      let l:by_reason[l:reason] = []
      call add(l:reasons, l:reason)
    endif
    call add(l:by_reason[l:reason], l:path)
  endfor
  let l:items = map(l:reasons[: 2], {_, r -> l:by_reason[r][0]
        \ . (len(l:by_reason[r]) > 1 ? ' and ' . (len(l:by_reason[r]) - 1) . ' more' : '') . ': ' . r})
  return len(l:paths) . ' branch(es) not expanded: ' . join(l:items, '; ')
        \ . (len(l:reasons) > 3 ? '; ...' : '')
endfunction

" Any step the user cancels or answers with nothing ends here: one message,
" nothing changed (REVIEW item 35).
function! s:cancelled() abort
  call cavim#ui#echo('Connect cancelled', 'None')
endfunction

" ---------------------------------------------------------------------------
" Main flow
" ---------------------------------------------------------------------------

" A stream takes the producer's name in both directions. In particular
" U_DMA.in_ready -> U_ISP.out_ready belongs to isp, not dma.
function! cavim#connect#wire_name(source, output, sink, input) abort
  let l:producer = a:source
  let l:field = matchstr(a:output, '\C^out_\zs\w\+$')
  if a:output ==# 'in_ready' && a:input ==# 'out_ready'
    let l:producer = a:sink
    let l:field = 'ready'
  endif
  if !empty(l:field)
    let l:name = tolower(substitute(matchstr(l:producer, '[^.]*$'), '^[Uu]_', '', ''))
    if l:name =~# '^\h\w*$'
      return l:name . '_' . l:field
    endif
  endif
  return cavim#names#plain(a:output)
endfunction

function! cavim#connect#start(module1, module2, ...) abort
  let l:uri = cavim#lsp#buffer_uri()
  let s:path_file = {}
  let s:children_cache = {}
  let s:unresolved = {}
  " The server must have parsed the buffer as it is now (an edit just made
  " would otherwise answer from a half-indexed design, review item 27b).
  call cavim#lsp#wait_parsed(bufnr('%'))
  let l:res = s:exec('lazyverilog.connectInfo', [l:uri, 'lazy'])
  if !l:res.ok
    call cavim#ui#error('Connect: ' . l:res.error)
    return
  endif
  let l:data = l:res.result
  if type(l:data) != v:t_dict || empty(l:data) || has_key(l:data, 'error')
    call cavim#ui#error('Connect: ' . (type(l:data) == v:t_dict ? get(l:data, 'error', 'no data') : 'no data'))
    return
  endif
  let l:mods = get(l:data, 'modules', {})
  let l:path_to_module = s:path_to_module_map(l:mods)
  let l:roots = get(l:data, 'roots', [])
  let s:uri = l:uri

  " Steps 1 and 3: the instances, from the project index (one request, kept
  " until something changes; review item B1).  A server without the index
  " falls back to walking the hierarchy node by node.
  " U_A.o_x: from the module the cursor is in, as CvConnectGroup takes it.
  let l:specs = [a:module1, a:module2]
  let l:here = ''
  for l:i in range(2)
    if l:specs[l:i] =~# '\.' && !has_key(l:mods, matchstr(l:specs[l:i], '^[^.]*'))
      if empty(l:here)
        let l:here = cavim#instpath#current('Connect: ')
        if empty(l:here)
          return
        endif
      endif
      let l:specs[l:i] = l:here . '.' . l:specs[l:i]
    endif
  endfor
  " A module name that does not exist is reported before anything is asked.
  for l:spec in l:specs
    if l:spec =~# '\.' && l:spec !~# '^[^.]\+\%(\.[^.]\+\)\+\.\h[a-zA-Z0-9_$]*$'
      call cavim#ui#error("Connect: invalid endpoint '" . l:spec . "': write path.port, as TOP.U_A.o_x, or U_A.o_x in this module")
      return
    endif
    if !empty(l:spec) && l:spec !~# '\.' && !has_key(l:mods, l:spec)
      let l:why = cavim#inst#absent(l:spec)
      if empty(l:why) && !a:0
        " Read since the list was made: once more.
        return cavim#connect#start(a:module1, a:module2, 1)
      endif
      call cavim#ui#error('Connect: ' . (l:why =~# 'still being indexed' ? l:why : "module '" . l:spec . "' not found"))
      return
    endif
  endfor
  let l:items = []
  for l:spec in l:specs
    if empty(l:spec)
      call add(l:items, 'parent:' . cavim#instpath#cursor_module())
    else
      call add(l:items, l:spec =~# '\.' ? matchstr(l:spec, '^.*\ze\.') : l:spec)
    endif
  endfor
  let l:idx = cavim#index#get(l:uri, l:items)
  if has_key(l:idx, 'error')
    if empty(l:specs[0]) || l:specs[0] =~# '\.' || l:specs[1] =~# '\.'
      call cavim#ui#error('Connect: no instance index from the server (' . l:idx.error . ')')
      return
    endif
  else
    for l:u in get(l:idx, 'unresolved', [])
      let s:unresolved[l:u.path] = l:u.reason
    endfor
    let l:text = cavim#index#from_text(l:idx)[2:]
    if !empty(s:unresolved) || !empty(l:text)
      call cavim#ui#warn('Connect: ' . join(filter([empty(s:unresolved) ? '' : s:unresolved_summary(), l:text],
            \ '!empty(v:val)'), '; '))
    endif
  endif

  " Steps 1-4 pick the two ends, 5 the names, 6 previews.  A step the user
  " answered can be gone back to (< Back in a menu, b in the preview); a
  " step that needed no answer is passed over both ways (E2).
  let l:ctx = {'uri': l:uri, 'idx': l:idx, 'roots': l:roots, 'mods': l:mods,
        \ 'p2m': l:path_to_module, 'specs': l:specs, 'widths': {},
        \ 'ends': [{}, {}], 'ports': ['', ''], 'names': {}, 'edited': {}}
  let l:ctx.tops = has_key(l:idx, 'error') ? [] : s:tops(l:uri, l:idx)
  " What is missing below a top that is not the project's is no matter.
  let s:warned = !empty(s:unresolved)
  let s:generated = {}
  let s:text_scopes = {}
  if !empty(l:ctx.tops)
    call filter(s:unresolved, 'index(l:ctx.tops, matchstr(v:key, "^[^.]*")) >= 0')
  endif
  let l:asked = []
  let l:step = 1
  while l:step <= 6
    let s:step_back = !empty(l:asked)
    let s:step_asked = 0
    if l:step == 1 || l:step == 3
      let l:r = s:step_instance(l:ctx, l:step == 1 ? 0 : 1)
    elseif l:step == 2 || l:step == 4
      let l:r = s:step_port(l:ctx, l:step == 2 ? 0 : 1)
    elseif l:step == 5
      let l:r = s:step_names(l:ctx)
    else
      let l:r = s:step_preview(l:ctx, !empty(l:asked))
    endif
    if l:r ==# 'stop'
      return
    elseif l:r ==# 'back'
      let l:step = remove(l:asked, -1)
      continue
    endif
    if s:step_asked && l:step < 6
      call add(l:asked, l:step)
    endif
    let l:step += 1
  endwhile

  " Step 7: apply; remember what each file was, for :CvUndo.
  if cavim#connect#apply_plan(l:ctx.route, l:ctx.view.files, l:ctx.plan.edit) && !empty(l:ctx.edited)
    let s:route_names[l:ctx.route] = copy(l:ctx.edited)
  endif
endfunction

" Steps 1 and 3: an end's instance, from the index, or by walking the
" hierarchy on a server without one.  Returns 'next', 'back' or 'stop'.
function! s:step_instance(ctx, which) abort
  let l:spec = a:ctx.specs[a:which]
  let s:step_prev = get(get(a:ctx.ends[a:which], 'inst', {}), 'hierarchical_path', '')
  if has_key(a:ctx.idx, 'error')
    let l:inst = s:select_instance(a:ctx.uri, a:ctx.roots, l:spec, a:ctx.p2m)
    let l:end = empty(l:inst) || has_key(l:inst, 'back') ? l:inst
          \ : {'inst': l:inst, 'module': l:spec, 'port': ''}
  else
    let l:end = s:resolve_end(a:ctx, a:which)
  endif
  if empty(l:end)
    return 'stop'
  elseif has_key(l:end, 'back')
    return 'back'
  endif
  if !get(l:end.inst, 'requires_elaboration', 0)
    call s:remember_index(l:end.inst, a:ctx.p2m)
  endif
  let a:ctx.ends[a:which] = l:end
  if a:which
    let a:ctx.common = s:common_parent(a:ctx)
    if type(a:ctx.common) != v:t_list
      return 'stop'
    endif
  endif
  return 'next'
endfunction

" An instance's ports with their elaborated widths and connections
" (instanceWidths), asked once per path.
function! s:inst_ports(ctx, path) abort
  if !has_key(a:ctx.widths, a:path)
    let l:ports = {}
    for l:p in get(get(cavim#width#query(a:ctx.uri, [a:path]), a:path, {}), 'ports', [])
      let l:ports[l:p.name] = l:p
    endfor
    let a:ctx.widths[a:path] = l:ports
  endif
  return a:ctx.widths[a:path]
endfunction

" `[7:0] 8b`, `1b`, or `?b` when the server could not work the width out.
function! s:width_text(p) abort
  let l:bits = get(a:p, 'bits', 0)
  return (empty(get(a:p, 'range', '')) ? '' : a:p.range . ' ') . (l:bits ? l:bits . 'b' : '?b')
endfunction

" A port's connection on its instance: free, tied (a constant) or connected.
function! s:conn_state(p) abort
  let l:expr = trim(get(get(a:p, 'actual', {}), 'expr', ''))
  if empty(l:expr)
    return ['free', 'unconnected']
  elseif l:expr =~# "^\\%(\\d*'[sS]\\=[bBoOdDhH]\\=\\x\\+\\|\\d\\+\\|'[01xXzZ]\\)$"
    return ['tied', 'tied ' . l:expr]
  endif
  return ['connected', 'connected ' . l:expr]
endfunction

" Menu rows for an end's ports of one direction (review item 41, E1):
" [{name, label}], each with direction, width on this instance and its
" connection.  Destination inputs are ordered free first, then tied, then
" connected, and within each those whose width matches the source first.
function! cavim#connect#port_rows(ports, actual, direction, ref_bits) abort
  let l:rows = []
  for l:p in a:ports
    if get(l:p, 'direction', '') !=# a:direction
      continue
    endif
    let l:name = get(l:p, 'name', '')
    let l:info = get(a:actual, l:name, {})
    let [l:state, l:conn] = empty(l:info) ? ['', ''] : s:conn_state(l:info)
    let l:bits = get(l:info, 'bits', 0)
    let l:match = a:ref_bits && l:bits == a:ref_bits
    let l:mark = !empty(l:info) && a:ref_bits > 0 && l:bits && !l:match ? '  WIDTH ' . l:bits . '!=' . a:ref_bits : ''
    let l:rank = a:ref_bits < 0 ? 0 : index(['free', 'tied', 'connected', ''], l:state) * 2 + !l:match
    call add(l:rows, {'name': l:name, 'rank': l:rank,
          \ 'label': printf('%s  %s  %s%s%s', l:name, a:direction,
          \   empty(l:info) ? '?b' : s:width_text(l:info), empty(l:conn) ? '' : '  ' . l:conn, l:mark)})
  endfor
  " Stable: by rank, then by name.
  return sort(l:rows, {a, b -> a.rank != b.rank ? a.rank - b.rank : (a.name ==# b.name ? 0 : (a.name <# b.name ? -1 : 1))})
endfunction

" Why name cannot be a net (direction '') or a port of that direction in
" module, '' when it can: every prompt for a name asks the server, which knows
" the keywords and everything the module declares.
function! cavim#connect#name_problem(uri, module, name, direction) abort
  let l:r = s:exec('lazyverilog.connectCheckName', [a:uri, a:module, a:name, a:direction])
  if l:r.ok && type(l:r.result) == v:t_dict
    return get(l:r.result, 'error', '')
  endif
  return a:name =~# '^\h[a-zA-Z0-9_$]*$' ? '' : "'" . a:name . "' is not a " . (empty(a:direction) ? 'valid' : 'port') . ' name'
endfunction

" Ask for a name until it can be used; '' when the user cancels.  used:
" {module: {name: direction}} of the route's other new ports.
function! s:ask_name(ctx, prompt, default, mod, dir, used) abort
  while 1
    let l:name = cavim#ui#input(a:prompt, a:default)
    if empty(l:name)
      return ''
    endif
    let l:problem = cavim#connect#name_problem(a:ctx.uri, a:mod, l:name, a:dir)
    if empty(l:problem) && !empty(a:dir) && get(get(a:used, a:mod, {}), l:name, a:dir) !=# a:dir
      let l:problem = "'" . l:name . "' is the route's " . a:used[a:mod][l:name] . ' of ' . a:mod . ' already'
    endif
    if empty(l:problem)
      return l:name
    endif
    call cavim#ui#error('Connect: ' . l:problem)
  endwhile
endfunction

let s:NEW_PORT = '+ New port'

" Steps 2 and 4: the source output or destination input port.  Picked from
" the ports of the module; a new port only through the explicit "+ New
" port" entry, never from a filter that matched nothing (review item 41).
function! s:step_port(ctx, which) abort
  let l:end = a:ctx.ends[a:which]
  let l:dir = a:which ? 'input' : 'output'
  let l:ports = get(get(a:ctx.mods, l:end.module, {}), 'ports', [])
  let l:names = map(filter(copy(l:ports), 'get(v:val, "direction", "") ==# l:dir'), 'v:val.name')
  if !empty(l:end.port)
    if index(l:names, l:end.port) < 0
      call cavim#ui#error("Connect: '" . l:end.port . "' is not an " . l:dir . ' of ' . l:end.module)
      return 'stop'
    endif
    let a:ctx.ports[a:which] = l:end.port
    return 'next'
  endif
  let l:path = l:end.inst.hierarchical_path
  let l:ref = -1
  if a:which
    let l:src = get(s:inst_ports(a:ctx, a:ctx.ends[0].inst.hierarchical_path), a:ctx.ports[0], {})
    let l:ref = get(l:src, 'bits', 0)
  endif
  let l:rows = cavim#connect#port_rows(l:ports, s:inst_ports(a:ctx, l:path), l:dir, l:ref)
  let l:labels = map(copy(l:rows), 'v:val.label') + [s:NEW_PORT . ' (add an ' . l:dir . ' to ' . l:end.module . ')']
  if s:step_back
    call add(l:labels, s:BACK)
  endif
  let l:title = (a:which ? 'Destination input' : 'Source output') . ' port of ' . l:path
        \ . (a:which && l:ref > 0 ? ' (source is ' . l:ref . 'b; free and matching first)' : '') . ':'
  let l:cur = index(map(copy(l:rows), 'v:val.name'), a:ctx.ports[a:which])
  if l:cur < 0
    " A destination without a free or tied input most often needs a new one.
    let l:cur = a:which && empty(filter(copy(l:rows), 'v:val.label !~# "  connected "')) ? len(l:rows) : 0
  endif
  let s:step_asked = 1
  while 1
    let l:i = cavim#ui#select(l:labels, l:title, '%s', l:cur)
    if l:i < 0
      call s:cancelled()
      return 'stop'
    elseif l:i < len(l:rows)
      let a:ctx.ports[a:which] = l:rows[l:i].name
      return 'next'
    elseif l:i > len(l:rows)
      return 'back'
    endif
    " + New port: a name that is not already a port; nothing typed goes back
    " to the menu (the interface is not touched until the preview's y).
    let l:new = cavim#ui#input('New ' . l:dir . ' port on ' . l:end.module
          \ . ' (every ' . l:end.module . ' instance gets it): ', a:which ? s:port_like(a:ctx.ports[0], l:ports) : '')
    if empty(l:new)
      continue
    elseif index(map(copy(l:ports), 'v:val.name'), l:new) >= 0
      call cavim#ui#error("Connect: " . l:end.module . " already has a port '" . l:new . "'; pick it from the list")
      continue
    endif
    let l:problem = cavim#connect#name_problem(a:ctx.uri, l:end.module, l:new, l:dir)
    if !empty(l:problem)
      call cavim#ui#error('Connect: ' . l:problem)
      continue
    endif
    let a:ctx.ports[a:which] = l:new
    return 'next'
  endwhile
endfunction

" The source port's name as an input of the module, by its prefix (o_x: i_x);
" '' when the module has a port of that name.
function! s:port_like(source, ports) abort
  let l:name = cavim#connect#dir_prefix(a:ports, 'input') . substitute(substitute(a:source, '^\c\%(io\|i\|o\)_\ze\h', '', ''), '\C_o$', '_i', '')
  return index(map(copy(a:ports), 'v:val.name'), l:name) >= 0 ? '' : l:name
endfunction

" The net at the common parent that clocks the instance at path, '' when that
" is not plain to see.
function! s:clock_net(ctx, path, port, depth) abort
  let l:parts = s:split_path(a:path)
  let l:name = cavim#protocol#clock_port(values(s:inst_ports(a:ctx, a:path)), a:port)
  while !empty(l:name) && len(l:parts) > a:depth
    let l:p = get(s:inst_ports(a:ctx, join(l:parts, '.')), l:name, {})
    if get(l:p, 'direction', '') !=# 'input'
      return ''
    endif
    let l:name = matchstr(trim(get(get(l:p, 'actual', {}), 'expr', '')), '^\h[a-zA-Z0-9_$]*$')
    call remove(l:parts, -1)
  endwhile
  return l:name
endfunction

" A line for the preview when the ends run on different clocks (nothing for a
" synchronizer as the destination: that is what it is for).
function! s:clock_note(ctx) abort
  let [l:lca, l:src, l:dst] = s:lca_len(a:ctx.p1, a:ctx.p2)
  if a:ctx.ends[1].module . ' ' . a:ctx.ports[1] =~? 'sync\|async\|cdc'
    return []
  endif
  let l:from = s:clock_net(a:ctx, a:ctx.p1, a:ctx.ports[0], l:lca)
  let l:to = s:clock_net(a:ctx, a:ctx.p2, a:ctx.ports[1], l:lca)
  return empty(l:from) || empty(l:to) || l:from ==# l:to ? []
        \ : [printf('! clock %s -> %s: another clock domain, and no synchronizer is on the way', l:from, l:to)]
endfunction

" Lines of module `module` in the file at uri (buffer if loaded, else disk).
function! s:module_lines(module, uri) abort
  if empty(a:uri) || empty(a:module)
    return []
  endif
  let l:lines = s:current_lines(fnamemodify(cavim#lsp#fname_from_uri(a:uri), ':p'))
  let l:start = match(l:lines, '\C^\s*\%(macro\)\=module\s\+\%(automatic\s\+\|static\s\+\)\=' . a:module . '\>')
  if l:start < 0
    return []
  endif
  let l:end = match(l:lines, '\C^\s*endmodule\>', l:start)
  return l:lines[l:start : l:end < 0 ? -1 : l:end]
endfunction

" Words used in the module (identifiers, comments stripped).
function! s:module_words(lines) abort
  let l:words = {}
  for l:l in a:lines
    for l:w in split(substitute(l:l, '//.*', '', ''), '[^a-zA-Z0-9_$]\+')
      if l:w =~# '^\h'
        let l:words[l:w] = 1
      endif
    endfor
  endfor
  return l:words
endfunction

" The prefix most of a module's ports of one direction carry (i_, o_, io_
" in either case), mirrored from the other direction when it has none.
function! cavim#connect#dir_prefix(ports, direction) abort
  for [l:dir, l:mirror] in [[a:direction, 0], [a:direction ==# 'input' ? 'output' : 'input', 1]]
    let l:names = map(filter(copy(a:ports), 'get(v:val, "direction", "") ==# l:dir'), 'v:val.name')
    let l:count = {}
    for l:n in l:names
      let l:p = matchstr(l:n, '^\c\%(io\|i\|o\)_')
      if !empty(l:p)
        let l:count[l:p] = get(l:count, l:p, 0) + 1
      endif
    endfor
    for [l:p, l:c] in items(l:count)
      if l:c * 2 > len(l:names)
        return !l:mirror ? l:p : get({'i_': 'o_', 'o_': 'i_', 'I_': 'O_', 'O_': 'I_'}, l:p, '')
      endif
    endfor
    if !empty(l:names)
      return ''
    endif
  endfor
  return ''
endfunction

" The same for projects that mark the direction behind the name: `_i` or `_o`
" when most ports of that direction (else of the other one) end so.
function! s:dir_suffix(ports, direction) abort
  let l:marks = {'input': '_i', 'output': '_o'}
  for l:dir in [a:direction, a:direction ==# 'input' ? 'output' : 'input']
    let l:names = map(filter(copy(a:ports), 'get(v:val, "direction", "") ==# l:dir'), 'v:val.name')
    if !empty(l:names)
      return len(filter(copy(l:names), 'v:val =~# l:marks[l:dir] . "$"')) * 2 > len(l:names) ? l:marks[a:direction] : ''
    endif
  endfor
  return ''
endfunction

" The one-letter prefix most nets declared in a module carry (w_, s_), or ''.
function! cavim#connect#net_prefix(lines, ...) abort
  let l:names = []
  for l:l in a:lines + (a:0 && empty(cavim#connect#net_prefix(a:lines)) ? a:1 : [])
    let l:m = matchlist(l:l, '\C^\s*\%(wire\|logic\|reg\)\>\%(\s\+\%(signed\|unsigned\)\)\=\%(\s*\[[^]]*\]\)*\s*\(\h\w*\)\s*[;,=]')
    if !empty(l:m)
      call add(l:names, l:m[1])
    endif
  endfor
  let l:count = {}
  for l:n in l:names
    let l:p = matchstr(l:n, '^\a_')
    if !empty(l:p)
      let l:count[l:p] = get(l:count, l:p, 0) + 1
    endif
  endfor
  for [l:p, l:c] in items(l:count)
    if l:c * 2 > len(l:names)
      return l:p
    endif
  endfor
  return ''
endfunction

" The signal's name along the route (review item 40, E2): a stream takes
" its producer's group name (isp_data); otherwise the source instance's
" short name and the port without its direction prefix (u_fifo.o_full ->
" fifo_full), never doubling a prefix the port already has.  The mark can stand
" behind the name, too (i_timer.expired_o -> timer_expired).
function! cavim#connect#base_name(source, output, sink, input) abort
  let l:stream = cavim#connect#wire_name(a:source, a:output, a:sink, a:input)
  let l:output = cavim#names#plain(a:output)
  if l:stream !=# l:output
    return l:stream
  endif
  let l:core = substitute(l:output, '^\c\%(io\|i\|o\)_\ze\h', '', '')
  let l:core = l:core ==# l:output ? substitute(l:core, '\C\w\zs_o$', '', '') : l:core
  let l:scope = tolower(substitute(matchstr(a:source, '[^.]*$'), '^\c\%(u\|i\|inst\)_', '', ''))
  if l:scope !~# '^\h\w*$' || l:core ==? l:scope || l:core =~? '^\V' . l:scope . '_'
    return l:core
  endif
  return l:scope . '_' . l:core
endfunction

" "a.b.c.x -> a.b.d.y" as "c.x -> d.y in a.b", for a line that has no room for both.
function! s:short_route(route) abort
  let l:ends = map(split(a:route, ' -> '), 'split(v:val, "\\.")')
  if len(l:ends) != 2
    return a:route
  endif
  let l:n = 0
  while l:n < min(map(copy(l:ends), 'len(v:val)')) - 1 && l:ends[0][l:n] ==# l:ends[1][l:n]
    let l:n += 1
  endwhile
  return l:n ? join(map(copy(l:ends), 'join(v:val[l:n :], ".")'), ' -> ') . ' in ' . join(l:ends[0][: l:n - 1], '.') : a:route
endfunction

" Step 5: the wire at the common root and a port on every level between,
" from the project's own prefixes (net prefix of the root module, port
" prefixes of each module).  Asked only for a name that is already used in
" its module; names the user typed are kept when a step is shown again.
function! s:step_names(ctx) abort
  let [l:p1, l:p2] = [a:ctx.ends[0].inst.hierarchical_path, a:ctx.ends[1].inst.hierarchical_path]
  let [l:port1, l:port2] = a:ctx.ports
  let a:ctx.route = l:p1 . '.' . l:port1 . ' -> ' . l:p2 . '.' . l:port2
  let a:ctx.p1 = l:p1
  let a:ctx.p2 = l:p2
  let [a:ctx.src_b, a:ctx.dst_b] = s:boundary_paths(l:p1, l:p2)
  call cavim#ui#result('Connect route: ' . a:ctx.route, 'None', 'Connect route: ' . s:short_route(a:ctx.route))
  let l:base = cavim#connect#base_name(l:p1, l:port1, l:p2, l:port2)
  let [l:lca, l:src, l:dst] = s:lca_len(l:p1, l:p2)
  " slots: [key, role, module, file of the module, direction]
  let l:root = join(l:src[: l:lca - 1], '.')
  let l:slots = [['wire', 'Wire at ' . l:root, get(a:ctx.p2m, l:root, ''),
        \ get(s:path_file, join(l:src[: l:lca], '.'), ''), '']]
  for [l:list, l:parts, l:dir, l:key] in [[a:ctx.src_b, l:src, 'output', 'src'], [a:ctx.dst_b, l:dst, 'input', 'dst']]
    for l:i in range(len(l:list))
      let l:path = l:list[l:i]
      let l:n = len(split(l:path, '\.'))
      call add(l:slots, [l:key . l:i, (l:dir ==# 'output' ? 'Output' : 'Input') . ' port on ' . l:path,
            \ get(a:ctx.p2m, l:path, ''), get(s:path_file, join(l:parts[: l:n], '.'), ''), l:dir])
    endfor
  endfor
  let l:reuse = s:pass_through(a:ctx, l:p1, l:port1, a:ctx.src_b, 'output', 'src')
  call extend(l:reuse, s:pass_through(a:ctx, l:p2, l:port2, reverse(copy(a:ctx.dst_b)), 'input', 'dst'))
  " Names typed for this route earlier in the session come back.
  call extend(a:ctx.edited, get(s:route_names, a:ctx.route, {}), 'keep')
  " The net prefix: the common root's, else that of the modules on the route.
  let l:all = []
  for l:slot in l:slots
    call extend(l:all, s:module_lines(l:slot[2], l:slot[3]))
  endfor
  for l:end in a:ctx.ends
    call extend(l:all, s:module_lines(get(a:ctx.p2m, matchstr(l:end.inst.hierarchical_path, '^.*\ze\.'), ''),
          \ get(l:end.inst, 'file_uri', '')))
  endfor
  let l:names = {}
  let l:conflicts = []
  let l:used = {}
  for [l:key, l:role, l:mod, l:file, l:dir] in l:slots
    let l:lines = s:module_lines(l:mod, l:file)
    let l:ports = get(get(a:ctx.mods, l:mod, {}), 'ports', [])
    let l:prefix = empty(l:dir) ? cavim#connect#net_prefix(l:lines, l:all) : cavim#connect#dir_prefix(l:ports, l:dir)
    let l:name = (l:base =~# '^\V' . l:prefix ? '' : l:prefix) . l:base . (empty(l:dir) ? '' : s:dir_suffix(l:ports, l:dir))
    if has_key(a:ctx.edited, l:key . '@' . l:role)
      let l:name = a:ctx.edited[l:key . '@' . l:role]
    elseif has_key(l:reuse, l:key)
      let l:name = l:reuse[l:key]
    else
      " The same module on both sides (core 0 to core 1): its output and its
      " input are two ports of one text.
      if !empty(l:dir) && get(get(l:used, l:mod, {}), l:name, l:dir) !=# l:dir
        let l:name .= l:dir ==# 'input' ? '_in' : '_out'
      endif
      if has_key(s:module_words(l:lines), l:name)
        call add(l:conflicts, [l:key, l:role, l:mod, l:name, s:module_words(l:lines), l:dir])
      endif
    endif
    let l:names[l:key] = l:name
    if !empty(l:dir)
      let l:used[l:mod] = extend(get(l:used, l:mod, {}), {l:name: l:dir})
    endif
  endfor
  let a:ctx.slots = l:slots
  call s:set_names(a:ctx, l:names)
  if empty(l:conflicts)
    return 'next'
  endif
  " A name in use may be the route already made: then there is nothing to
  " ask, and the preview says so.
  let l:probe = s:exec('lazyverilog.connectApplyPreview', s:apply_args(a:ctx))
  if l:probe.ok && type(l:probe.result) == v:t_dict && !has_key(l:probe.result, 'error')
        \ && empty(get(l:probe.result, 'edits', []))
    return 'next'
  endif
  let s:step_asked = 1
  for [l:key, l:role, l:mod, l:name, l:words, l:dir] in l:conflicts
    let l:free = l:name
    let l:n = 1
    while has_key(l:words, l:free)
      let l:n += 1
      let l:free = l:name . '_' . l:n
    endwhile
    let l:new = s:ask_name(a:ctx, printf("'%s' is already used in %s. %s: ", l:name, l:mod, l:role),
          \ l:free, l:mod, l:dir, l:used)
    if empty(l:new)
      call s:cancelled()
      return 'stop'
    endif
    let l:names[l:key] = l:new
    let a:ctx.edited[l:key . '@' . l:role] = l:new
    if !empty(l:dir)
      let l:used[l:mod] = extend(get(l:used, l:mod, {}), {l:new: l:dir})
    endif
  endfor
  call s:set_names(a:ctx, l:names)
  return 'next'
endfunction

" Ports the signal already passes through, level by level from the end
" outwards: while the end's port is wired straight to a port of the same
" direction on the enclosing module, that port is the one to use (keys
" src<i> / dst<i> as in the slots).  boundaries: nearest level first.  When
" the source's chain reaches the common root on a plain net, that net is the
" wire (key wire).
function! s:pass_through(ctx, path, port, boundaries, dir, key) abort
  let l:out = {}
  let l:sig = get(get(get(s:inst_ports(a:ctx, a:path), a:port, {}), 'actual', {}), 'expr', '')
  let l:n = len(a:boundaries)
  for l:i in range(l:n)
    let l:b = a:boundaries[l:i]
    let l:ports = get(get(a:ctx.mods, get(a:ctx.p2m, l:b, ''), {}), 'ports', [])
    if l:sig !~# '^\h\w*$' || empty(filter(copy(l:ports), 'v:val.name ==# l:sig && get(v:val, "direction", "") ==# a:dir'))
      break
    endif
    let l:out[a:key . (a:key ==# 'src' ? l:i : l:n - 1 - l:i)] = l:sig
    let l:sig = get(get(get(s:inst_ports(a:ctx, l:b), l:sig, {}), 'actual', {}), 'expr', '')
  endfor
  " The source's own net at the common root is the wire.
  if a:key ==# 'src' && len(l:out) == l:n && l:sig =~# '^\h\w*$'
    let l:out.wire = l:sig
  endif
  return l:out
endfunction

function! s:set_names(ctx, names) abort
  let a:ctx.names = {'wire': a:names.wire,
        \ 'src': map(range(len(a:ctx.src_b)), 'a:names["src" . v:val]'),
        \ 'dst': map(range(len(a:ctx.dst_b)), 'a:names["dst" . v:val]')}
endfunction

function! s:apply_args(ctx) abort
  return [a:ctx.uri, a:ctx.p1, a:ctx.ports[0], a:ctx.p2, a:ctx.ports[1], a:ctx.names.wire,
        \ join(a:ctx.names.src, "\n"), join(reverse(copy(a:ctx.names.dst)), "\n")] + a:ctx.common
endfunction

" Step 6: preview, after the files on the route are open in the server.
" y applies, e renames (each name offered as last typed), d switches between
" the summary and the real diff, b goes back to the last step that asked
" (review items 43, A5, E2).
function! s:step_preview(ctx, can_back) abort
  if !cavim#connect#open_route_files(s:route_files(a:ctx.p1, a:ctx.p2))
    call cavim#ui#error('Connect: not applied, the server did not open every file on the route')
    return 'stop'
  endif
  let a:ctx.width = cavim#width#route(a:ctx.uri, a:ctx.p1, a:ctx.ports[0], a:ctx.p2, a:ctx.ports[1])
  let l:clocks = s:clock_note(a:ctx)
  while 1
    let l:plan = s:plan(s:apply_args(a:ctx))
    if empty(l:plan)
      return 'stop'
    endif
    let l:view = s:preview_view(l:plan, a:ctx.route, a:ctx.p2m, [a:ctx.p1, a:ctx.p2], a:ctx.common)
    " What the ends say of each other, and what a net or port that is already
    " on the way says of them.
    let l:doubts = get(l:plan.preview, 'confirm', [])
    call extend(l:view.lines, a:ctx.width.lines + l:clocks + l:doubts, 2)
    call cavim#ui#preview('Connect Preview', l:view.lines)
    let l:doubts = (empty(a:ctx.width.warning) ? [] : [a:ctx.width.warning]) + l:doubts
    if !empty(l:doubts) && !cavim#ui#confirm(join(l:doubts, "\n") . "\nContinue?", "&Continue\n&Cancel", 2)
      call cavim#ui#close_preview()
      call s:cancelled()
      return 'stop'
    endif
    " Replacing what a destination input is connected to needs its own yes,
    " old and new side by side; the default keeps it (review item 39).
    let l:overrides = get(l:plan.preview, 'overrides', [])
    if !empty(l:overrides)
      let l:msg = 'Connect would replace ' . len(l:overrides) . ' existing connection(s):'
      for l:o in l:overrides
        let l:msg .= printf("\n  %s.%s: %s -> %s", get(l:o, 'path', ''), get(l:o, 'port', ''),
              \ get(l:o, 'old', ''), get(l:o, 'new', ''))
        " An existing port on the way: everything it feeds changes with it.
        let l:loads = get(l:o, 'loads', [])
        for l:load in l:loads[: 4]
          let l:msg .= "\n      also changes " . l:load
        endfor
        if len(l:loads) > 5
          let l:msg .= "\n      also changes ... (" . len(l:loads) . ' in all, see the preview)'
        endif
      endfor
      if !cavim#ui#confirm(l:msg . "\nReplace them?", "&Replace\n&Cancel", 2)
        call cavim#ui#close_preview()
        call cavim#ui#echo('Connect cancelled: existing connections kept, nothing changed', 'None')
        return 'stop'
      endif
    endif
    let l:buttons = "&Apply\n&Edit names\n&Diff" . (a:can_back ? "\n&Back" : '')
    let l:diff_shown = 0
    while 1
      let l:choice = cavim#ui#confirm_choice('Apply Connect changes?', l:buttons, 1)
      if l:choice != 3
        break
      endif
      let l:diff_shown = !l:diff_shown
      call cavim#ui#preview('Connect Preview', l:diff_shown ? l:view.diff : l:view.lines)
    endwhile
    call cavim#ui#close_preview()
    if l:choice == 1
      let a:ctx.plan = l:plan
      let a:ctx.view = l:view
      return 'next'
    elseif l:choice == 2
      if !s:edit_names(a:ctx)
        call s:cancelled()
        return 'stop'
      endif
      continue
    elseif l:choice == 4
      return 'back'
    endif
    call s:cancelled()
    return 'stop'
  endwhile
endfunction

" Group routes and single-port routes share the same file-level undo record.
function! cavim#connect#apply_plan(route, files, edit) abort
  let l:record = {'route': a:route, 'files': []}
  for l:fname in sort(keys(a:files))
    call add(l:record.files, {'fname': l:fname, 'before': a:files[l:fname].before})
  endfor
  if cavim#lsp#apply_workspace_edit(a:edit, '', 1) > 0
    for l:f in l:record.files
      let l:bnr = cavim#lsp#file_bufnr(l:f.fname)
      let l:f.after = l:bnr > 0 && bufloaded(l:bnr) ? getbufline(l:bnr, 1, '$') : cavim#lsp#file_lines(l:f.fname)
      let l:f.saved = index(g:cavim_last_apply.saved, l:f.fname) >= 0
    endfor
    let s:last_connect = l:record
    if empty(g:cavim_last_apply.failed)
      call cavim#ui#echo('Connect: applied (:CvUndo undoes it in every file)' . cavim#lsp#unsaved_note('; ', ''), 'None')
    endif
    return 1
  endif
  return 0
endfunction

" The server writes `.port (net)`: in an instance whose other connections are
" written `( net )`, the new one is, too.
function! s:inner_blanks(changes) abort
  for [l:uri, l:edits] in items(a:changes)
    let l:before = s:current_lines(cavim#lsp#fname_from_uri(l:uri))
    let l:after = cavim#lsp#apply_text_edits_to_lines(l:before, l:edits)
    let l:shift = 0
    for l:edit in sort(copy(l:edits), {a, b -> a.range.start.line - b.range.start.line})
      let l:new = split(l:edit.newText, "\n", 1)
      let l:at = l:edit.range.start.line + l:shift
      let l:shift += len(l:new) - 1 - (l:edit.range.end.line - l:edit.range.start.line)
      if len(l:new) < 2 || l:after[l:at : l:at + len(l:new) - 2] !=# l:new[:-2]
        continue
      endif
      for l:i in range(len(l:new) - 1)
        let l:m = matchlist(l:new[l:i], '^\(\s*\.\h\k*\s*(\)\(\h\k*\)\().*\)$')
        if empty(l:m) || index(l:before, l:new[l:i]) >= 0
          continue
        endif
        let [l:top, l:end] = [l:at + l:i, l:at + l:i]
        while l:top > 0 && l:after[l:top-1] =~# '^\s*\%([.`]\|//\|$\)'
          let l:top -= 1
        endwhile
        while l:end + 1 < len(l:after) && l:after[l:end+1] =~# '^\s*\%([.`]\|//\|$\)'
          let l:end += 1
        endwhile
        let l:style = cavim#inst#binding_style(filter(l:after[l:top : l:end], 'v:key != l:at + l:i - l:top'), '')
        if l:style.blanks > 0
          let l:new[l:i] = l:m[1] . cavim#inst#binding_net(l:m[2], l:style) . l:m[3]
        endif
      endfor
      let l:edit.newText = join(l:new, "\n")
    endfor
  endfor
endfunction

" Preview and edit for apply_args, checked against each other; {} after
" reporting why not (nothing changed).
function! s:plan(apply_args) abort
  " A file opened just now is in the server's module index a little after
  " its diagnostics; until then the preview says "module 'x' not found".
  let l:pres = s:exec('lazyverilog.connectApplyPreview', a:apply_args)
  let l:tries = 0
  while l:tries < 20 && l:pres.ok && type(l:pres.result) == v:t_dict
        \ && get(l:pres.result, 'error', '') =~# "^\\%(root \\)\\=module '.*' not found$\\|still being parsed"
    call cavim#lsp#pause(l:tries, 200)
    let l:pres = s:exec('lazyverilog.connectApplyPreview', a:apply_args)
    let l:tries += 1
  endwhile
  if !l:pres.ok
    call cavim#ui#error('Connect: ' . l:pres.error)
    return {}
  endif
  let l:preview = l:pres.result
  if type(l:preview) != v:t_dict || empty(l:preview) || has_key(l:preview, 'error')
    call cavim#ui#error('Connect: ' . (type(l:preview) == v:t_dict ? get(l:preview, 'error', 'no preview') : 'no preview'))
    return {}
  endif
  " The edit is only computed here (no change yet): the preview shows its
  " real lines and diff, and a promise it does not keep stops everything.
  let l:ares = s:exec('lazyverilog.connectApply', a:apply_args)
  if !l:ares.ok
    call cavim#ui#error('Connect apply: ' . l:ares.error)
    return {}
  endif
  if empty(get(l:preview, 'edits', [])) && (type(l:ares.result) != v:t_dict || empty(l:ares.result))
    call cavim#ui#echo('Connect: already connected that way; nothing to change', 'None')
    return {}
  endif
  if type(l:ares.result) != v:t_dict || empty(l:ares.result) || has_key(l:ares.result, 'error')
    call cavim#ui#error('Connect: ' . (type(l:ares.result) == v:t_dict
          \ ? get(l:ares.result, 'error', 'nothing to change') : 'nothing to change'))
    return {}
  endif
  call s:inner_blanks(get(l:ares.result, 'changes', {}))
  let l:missing = s:missing_edits(l:preview, l:ares.result)
  if !empty(l:missing)
    call cavim#ui#error("Connect: not applied, no file was changed. The server's edit"
          \ . " lacks these previewed changes:\n  " . join(l:missing, "\n  "))
    return {}
  endif
  return {'preview': l:preview, 'edit': l:ares.result}
endfunction

" What the file's buffer or disk holds now.
function! s:current_lines(fname) abort
  let l:bnr = cavim#lsp#file_bufnr(a:fname)
  return l:bnr > 0 && bufloaded(l:bnr) ? getbufline(l:bnr, 1, '$') : cavim#lsp#file_lines(a:fname)
endfunction

" Where a file stands and what applying will do with it.  a:1: every file
" of the edit (default: this one), which is saved whole or not at all.
function! cavim#connect#file_state(fname, ...) abort
  let l:bnr = cavim#lsp#file_bufnr(a:fname)
  let l:loaded = l:bnr > 0 && bufloaded(l:bnr)
  let l:st = []
  call add(l:st, l:loaded && getbufvar(l:bnr, '&modified') ? 'has unsaved changes' : 'saved')
  if filereadable(a:fname) && !filewritable(a:fname)
    call add(l:st, 'read-only')
  endif
  if cavim#lsp#edit_stays_unsaved(a:0 ? a:1 : [a:fname])
    call add(l:st, 'change stays unsaved in its buffer')
  else
    call add(l:st, 'will be saved')
  endif
  return join(l:st, ', ')
endfunction

" [[path, where the text has it], ...] of the instances of module in index: one
" place of the text is many instances, below several tops or in a loop.
function! s:placed(index, module) abort
  let l:out = []
  for l:g in filter(copy(a:index.groups), 'v:val.module_name ==# a:module')
    let l:at = string([get(l:g, 'file_uri', ''), get(l:g, 'parent_module', ''), get(l:g, 'line', 0)])
    let l:out += map(cavim#index#paths(a:index, l:g), '[v:val, l:at . substitute(matchstr(v:val, "[^.]*$"), "\\[.*", "", "")]')
  endfor
  return l:out
endfunction

" The instances that an edit at the places of the route does not reach.
function! s:off_route(placed, on_route) abort
  let l:reached = {}
  for [l:path, l:at] in a:placed
    if !empty(filter(copy(a:on_route), 'v:val ==# l:path || stridx(v:val, l:path . ".") == 0'))
      let l:reached[l:at] = 1
    endif
  endfor
  return sort(map(filter(copy(a:placed), '!has_key(l:reached, v:val[1])'), 'v:val[0]'))
endfunction

" {lines: summary by file, diff: unified diff by file, files: {fname: {before}}}
" for the preview window.  on_route: the two instance paths (instances of a
" changed module elsewhere are listed apart).  common: the parent of both and
" its module when it is generated: every instance of it gets the wiring.
function! s:preview_view(plan, route, path_to_module, on_route, common) abort
  let l:preview = a:plan.preview
  let l:lines = [printf('Connect %s   %s %s at %s', a:route, substitute(get(l:preview, 'wire_type', ''), '\C^\%(wire\>\)\@!', 'wire ', ''),
        \ get(l:preview, 'wire_name', ''), get(l:preview, 'lca_module', '')), '']
  " An end is only there with a macro: so is all that is written (connect-4).
  if !empty(get(l:preview, 'conditions', []))
    call insert(l:lines, 'Everything new stands inside ' . join(l:preview.conditions, ' '), 1)
  endif
  " Modules that get a port: every instance of them changes (review 42).
  let l:changed = {}
  for l:e in get(l:preview, 'edits', [])
    let l:m = matchlist(get(l:e, 'description', ''), '\C^add \%(input\|output\|inout\)\>.* to \(\k\+\)$')
    if !empty(l:m)
      let l:changed[l:m[1]] = 1
    endif
  endfor
  let l:warn = []
  let l:on_route = a:on_route
  if !empty(a:common)
    let l:pi = cavim#index#groups(s:uri, [a:common[1]])
    let l:parents = has_key(l:pi, 'error') ? [a:common[0]]
          \ : sort(flatten(map(filter(copy(l:pi.groups), 'v:val.module_name ==# a:common[1]'), 'cavim#index#paths(l:pi, v:val)')))
    let l:on_route = flattennew(map(copy(a:on_route), {_, r -> map(copy(l:parents), 'v:val . strpart(r, len(a:common[0]))')}))
    call insert(l:lines, printf('All %d instance(s) of %s get this wiring: %s', len(l:parents), a:common[1],
          \ join(l:parents[: 2], ', ') . (len(l:parents) > 3 ? ', ...' : '')), 1)
  endif
  let l:mi = empty(l:changed) ? {} : cavim#index#groups(s:uri, keys(l:changed))
  for l:mod in sort(keys(l:changed))
    let l:insts = has_key(l:mi, 'error')
          \ ? sort(filter(keys(a:path_to_module), 'a:path_to_module[v:val] ==# l:mod'))
          \ : sort(flatten(map(filter(copy(l:mi.groups), 'v:val.module_name ==# l:mod'), 'cavim#index#paths(l:mi, v:val)')))
    let l:off = has_key(l:mi, 'error') ? s:off_route(map(copy(l:insts), '[v:val, v:val]'), l:on_route)
          \ : s:off_route(s:placed(l:mi, l:mod), l:on_route)
    call add(l:lines, printf('Module %s changes: %d instance(s): %s', l:mod, len(l:insts),
          \ join(l:insts[: 4], ', ') . (len(l:insts) > 5 ? ', ...' : '')))
    if !empty(l:off)
      call add(l:warn, printf('%s also changes in %d instance(s) off the route; the new port stays unconnected there: %s',
            \ l:mod, len(l:off), join(l:off[: 4], ', ') . (len(l:off) > 5 ? ', ...' : '')))
    endif
  endfor
  if !empty(l:changed)
    call add(l:lines, '')
  endif
  let l:files = {}
  let l:diff = [l:lines[0], '']
  let l:changes = get(a:plan.edit, 'changes', {})
  let l:by_name = {}
  for [l:uri, l:edits] in items(l:changes)
    let l:by_name[fnamemodify(cavim#lsp#fname_from_uri(l:uri), ':p')] = l:edits
  endfor
  for l:fname in sort(keys(l:by_name))
    let l:edits = l:by_name[l:fname]
    let l:before = s:current_lines(l:fname)
    let l:after = cavim#lsp#apply_text_edits_to_lines(copy(l:before), l:edits)
    let l:files[l:fname] = {'before': l:before}
    let l:short = fnamemodify(l:fname, ':~:.')
    let l:first = min(map(copy(l:edits), 'get(get(get(v:val, "range", {}), "start", {}), "line", 0)')) + 1
    call add(l:lines, printf('== %s   [%s]', l:short, cavim#connect#file_state(l:fname, keys(l:by_name))))
    for l:e in get(l:preview, 'edits', [])
      if s:item_in_file(l:e, l:fname)
        let l:ln = get(l:e, 'line', 0) > 0 ? l:e.line : l:first
        call add(l:lines, printf('   L%-5d %s%s', l:ln, get(l:e, 'is_warning', 0) ? '[WARN] ' : '',
              \ get(l:e, 'description', '')))
      endif
    endfor
    call add(l:diff, '== ' . l:short)
    call extend(l:diff, map(split(diff(l:before, l:after, {'output': 'unified'}), "\n"), '"   " . v:val'))
  endfor
  call add(l:lines, '')
  for l:k in get(l:preview, 'kept', [])
    call add(l:lines, '  keep ' . l:k)
  endfor
  for l:o in get(l:preview, 'overrides', [])
    call add(l:lines, printf('  [REPLACE] %s.%s: %s -> %s', get(l:o, 'path', ''),
          \ get(l:o, 'port', ''), get(l:o, 'old', ''), get(l:o, 'new', '')))
  endfor
  for l:w in get(l:preview, 'warnings', []) + l:warn
    call add(l:lines, '  [WARN] ' . l:w)
  endfor
  if !empty(s:unresolved)
    call add(l:lines, '  [WARN] instance search incomplete: ' . s:unresolved_summary())
  endif
  return {'lines': l:lines, 'diff': l:diff, 'files': l:files}
endfunction

" e in the preview: the names again, each offered as last typed; what is
" typed is kept if a step is shown again.  0 when one is answered with nothing.
function! s:edit_names(ctx) abort
  let l:names = {'wire': a:ctx.names.wire}
  for l:i in range(len(a:ctx.src_b))
    let l:names['src' . l:i] = a:ctx.names.src[l:i]
  endfor
  for l:i in range(len(a:ctx.dst_b))
    let l:names['dst' . l:i] = a:ctx.names.dst[l:i]
  endfor
  let l:used = {}
  for [l:key, l:role, l:mod, l:file, l:dir] in a:ctx.slots
    let l:prompt = l:key ==# 'wire' ? 'Wire name at common root: ' : l:role . ': '
    let l:n = s:ask_name(a:ctx, l:prompt, l:names[l:key], l:mod, l:dir, l:used)
    if empty(l:n)
      return 0
    endif
    if !empty(l:dir)
      let l:used[l:mod] = extend(get(l:used, l:mod, {}), {l:n: l:dir})
    endif
    let l:names[l:key] = l:n
    let a:ctx.edited[l:key . '@' . l:role] = l:n
  endfor
  call s:set_names(a:ctx, l:names)
  return 1
endfunction

" ---------------------------------------------------------------------------
" :CvUndo (review item 45, A5): put every file of the last Connect back,
" only if none changed since (buffer or disk); else nothing is touched.  A file that
" u has put back already is left as it is.
" ---------------------------------------------------------------------------

let s:last_connect = {}

" Same-layer group edits stay in the visible source buffer.
function! cavim#connect#remember_group(route, before) abort
  let s:last_connect = {'route': a:route, 'files': [
        \ {'fname': expand('%:p'), 'before': a:before, 'after': getline(1, '$'), 'saved': 0}]}
endfunction

" A rename that was made: before has {file: its lines} from before the edit.
function! cavim#connect#remember_rename(route, before) abort
  let l:saved = map(copy(get(get(g:, 'cavim_last_apply', {}), 'saved', [])), 'fnamemodify(v:val, ":p")')
  let s:last_connect = {'what': 'rename', 'route': a:route, 'files': map(items(a:before), {_, v ->
        \ {'fname': v[0], 'before': v[1], 'after': s:current_lines(v[0]), 'saved': index(l:saved, v[0]) >= 0}})}
  call filter(s:last_connect.files, 'v:val.before !=# v:val.after')
endfunction

" {file: its lines}, those of its buffer when it is loaded.
function! cavim#connect#lines_of(fnames) abort
  let l:all = {}
  for l:fname in a:fnames
    let l:all[fnamemodify(l:fname, ':p')] = s:current_lines(l:fname)
  endfor
  return l:all
endfunction

function! cavim#connect#last() abort
  return s:last_connect
endfunction

function! cavim#connect#undo() abort
  if empty(s:last_connect)
    call cavim#ui#warn('CvUndo: nothing to undo; u undoes the last change of this file (CvUndo is for connections, CvUpdate and a rename)')
    return 0
  endif
  let l:conflicts = []
  let l:files = []
  let l:by_u = 0
  " (The route of :CvUpdate starts with its name.)
  let l:what = get(s:last_connect, 'what', matchstr(s:last_connect.route, '^Cv\u\w*'))
  let l:what = empty(l:what) ? 'Connect' : l:what
  for l:f in s:last_connect.files
    let l:bnr = cavim#lsp#file_bufnr(l:f.fname)
    let l:loaded = l:bnr > 0 && bufloaded(l:bnr)
    let l:now = s:current_lines(l:f.fname)
    if l:now !=# l:f.after && l:now !=# l:f.before
      call add(l:conflicts, [l:f.fname, (l:loaded ? 'buffer' : 'file') . ' changed since the ' . l:what])
      let l:by_u = l:by_u || l:loaded
    elseif l:loaded && !getbufvar(l:bnr, '&modified') && filereadable(l:f.fname)
          \ && cavim#lsp#file_lines(l:f.fname) !=# l:now
      call add(l:conflicts, [l:f.fname, 'changed on disk since the ' . l:what . ' (:checktime to reload)'])
    elseif l:f.saved && filereadable(l:f.fname) && !filewritable(l:f.fname)
      call add(l:conflicts, [l:f.fname, 'read-only'])
    elseif l:now !=# l:f.before || l:f.saved && l:loaded && getbufvar(l:bnr, '&modified')
      call add(l:files, l:f)
    endif
  endfor
  if !empty(l:conflicts)
    call cavim#ui#error('CvUndo: nothing undone; these files changed since the ' . l:what . ':'
          \ . join(map(copy(l:conflicts), '"\n  " . fnamemodify(v:val[0], ":~:.") . ": " . v:val[1]'), '')
          \ . (l:by_u ? "\nTake the later change back with u in that file, then :cvundo again" : ''))
    return 0
  elseif empty(l:files)
    call cavim#ui#echo('CvUndo: nothing to do, all files are as before the ' . l:what . ' already', 'None')
    return 0
  endif
  let l:route = s:last_connect.route
  if !cavim#ui#confirm('Undo ' . (stridx(l:route, l:what . ' ') == 0 ? '' : l:what . ' ') . l:route . ' in ' . len(l:files)
        \ . ' file(s)?' . join(map(copy(l:files), '"\n  " . fnamemodify(v:val.fname, ":~:.")'), ''),
        \ "&Undo\n&Cancel", 2)
    call cavim#ui#echo('CvUndo: cancelled, nothing changed', 'None')
    return 0
  endif
  let l:failed = []
  for l:f in l:files
    let l:bnr = cavim#lsp#file_bufnr(l:f.fname)
    if l:bnr < 0
      let l:bnr = bufadd(l:f.fname)
    endif
    if !bufloaded(l:bnr)
      " silent!: error E325 for a swap file would leave the rest as it is.
      silent! call bufload(l:bnr)
    endif
    " Only the lines that differ: the cursor and the marks stay, also in a file
    " that is in no window.
    call cavim#lsp#replace_changed_lines(l:bnr, getbufline(l:bnr, 1, '$'), l:f.before)
    call cavim#lsp#sync_buffer(l:bnr)
    if l:f.saved
      let l:err = cavim#lsp#write_buffer(l:bnr)
      if !empty(l:err)
        call add(l:failed, [l:f.fname, l:err])
      endif
    elseif filereadable(l:f.fname) && cavim#lsp#file_lines(l:f.fname) ==# l:f.before
      " As in the file again: u clears the mark then too, and :qa may leave.
      call setbufvar(l:bnr, '&modified', 0)
    endif
  endfor
  let s:last_connect = {}
  " Names typed for an undone route are not offered again.
  silent! call remove(s:route_names, l:route)
  call cavim#nav#outline_refresh()
  if !empty(l:failed)
    call cavim#ui#error('CvUndo: restored, but could not save:'
          \ . join(map(copy(l:failed), '"\n  " . fnamemodify(v:val[0], ":~:.") . ": " . v:val[1]'), ''))
    return 0
  endif
  " Files that were saved with the change have it on disk still.
  let l:open = len(filter(copy(l:files), 'cavim#lsp#file_bufnr(v:val.fname) != bufnr("%")'
        \ . ' && getbufvar(cavim#lsp#file_bufnr(v:val.fname), "&modified")'))
  let l:save = l:open ? printf('%d other file%s not saved, :wall', l:open, l:open == 1 ? '' : 's') : ''
  call cavim#ui#result('CvUndo: undid ' . l:route . (l:open ? '; ' . l:save : ''), 'None',
        \ 'CvUndo: ' . (l:open ? l:save . '; ' : '') . 'undid ' . s:short_route(l:route))
  return 1
endfunction

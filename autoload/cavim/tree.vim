" RtlTree / RtlTreeReverse — module hierarchy window (port of the Neovim
" plugin's RtlTree implementation).

if exists('g:autoloaded_cavim_tree')
  finish
endif
let g:autoloaded_cavim_tree = 1

let s:last_command = 'lazyverilog.rtlTree'
let s:last_source_buf = -1
let s:last_align = v:null
let s:path_mode_warned = 0
let s:tree_buf_name = 'CavimRtlTree'
let s:switches = 0

" ---------------------------------------------------------------------------
" Commands
" ---------------------------------------------------------------------------

function! cavim#tree#command(mode, argstr) abort
  let l:arg = cavim#ui#trim(a:argstr)
  let l:align = v:null
  if l:arg ==# 'align'
    let l:align = 1
  elseif l:arg ==# 'noalign'
    let l:align = 0
  elseif l:arg !=# ''
    call cavim#ui#error(['Usage: :CvTree [align|noalign]', 'Usage: :CvTreeReverse [align|noalign]',
          \ 'Usage: :CvTreeElab [align|noalign]; it starts at the first module of the current file'][a:mode])
    return
  endif
  call cavim#tree#open(a:mode, l:align)
endfunction

" Keep the full-tree protocol available to analysis callers. Only the tree
" window asks for a projection. Page limits are per stable node, not line.
function! cavim#tree#view_args(state) abort
  let l:depth = get(cavim#config().rtltree, 'depth', 1)
  let l:limits = []
  for [l:key, l:n] in items(get(a:state, 'limits', {}))
    call add(l:limits, l:n . ' ' . l:key)
  endfor
  return ['view', type(l:depth) == v:t_number && l:depth >= 0 ? l:depth : 1,
        \ join(l:limits, "\n"), get(a:state, 'filter', '')]
endfunction

function! cavim#tree#more() abort
  let l:d = get(b:cavim_rtltree_line_data, line('.') - 1, {})
  if foldclosed('.') >= 0
    normal! zo
  elseif get(l:d, 'remaining', 0) > 0
    let l:state = deepcopy(b:cv_view)
    let l:state.limits[l:d.key] = l:d.loaded + 128
    call cavim#tree#refresh(l:state)
  endif
endfunction

function! cavim#tree#filter(clear) abort
  let l:term = a:clear ? '' : cavim#ui#input('Instance, module or path: ', b:cv_view.filter)
  if (!a:clear && empty(l:term)) || l:term ==# b:cv_view.filter
    return
  endif
  let l:state = {'limits': {}, 'filter': l:term}
  if empty(b:cv_view.filter)
    let l:state.original = b:cv_view
    let l:state.saved = s:capture()
  elseif a:clear
    let l:state = copy(b:cv_view.original)
    let l:state.restore = b:cv_view.saved
  else
    let l:state.original = b:cv_view.original
    let l:state.saved = b:cv_view.saved
  endif
  call cavim#tree#refresh(l:state)
endfunction

" Paths copied from a tree rooted at a submodule say so (RTL-C).
function! s:root_is_top(uri) abort
  let l:rev = cavim#lsp#execute('lazyverilog.rtlTreeReverse', [a:uri, 'view', 1])
  return !(l:rev.ok && type(l:rev.result) == v:t_dict && !empty(get(l:rev.result, 'children', [])))
endfunction

function! cavim#tree#open(mode, align_override) abort
  let l:src_buf = get(b:, 'cavim_rtltree_source_buf', bufnr('%'))
  if !bufloaded(l:src_buf)
    call cavim#ui#warn('RtlTree: no source buffer')
    return
  endif
  let l:cmd = ['lazyverilog.rtlTree', 'lazyverilog.rtlTreeReverse', 'lazyverilog.rtlTreeElab'][a:mode]
  let l:name = ['RtlTree', 'RtlTreeReverse', 'RtlTreeElab'][a:mode]
  if index(['verilog', 'systemverilog'], getbufvar(l:src_buf, '&filetype')) < 0
    " Say why instead of "no hierarchy found" (#10).
    call cavim#ui#warn(printf('%s: %s is not a Verilog/SystemVerilog buffer; run it from an RTL source window',
          \ l:name, empty(bufname(l:src_buf)) ? 'this window' : fnamemodify(bufname(l:src_buf), ':t')))
    return
  endif
  if a:mode == 2
    call cavim#lsp#wait_parsed(l:src_buf)
  endif
  let l:uri = cavim#lsp#buffer_uri(l:src_buf)
  let l:state = {'limits': {}, 'filter': ''}
  let l:res = cavim#lsp#execute(l:cmd, [l:uri] + cavim#tree#view_args(l:state))
  if a:mode != 2 && l:res.ok && (type(l:res.result) != v:t_dict || empty(l:res.result))
    " A file opened a moment ago may not be parsed yet: wait, ask again.
    call cavim#lsp#wait_parsed(l:src_buf)
    let l:res = cavim#lsp#execute(l:cmd, [l:uri] + cavim#tree#view_args(l:state))
  endif
  if !l:res.ok
    call cavim#ui#error('RtlTree: ' . l:res.error)
    return
  endif
  if type(l:res.result) != v:t_dict || empty(l:res.result)
    call cavim#ui#warn(l:cmd ==# 'lazyverilog.rtlTreeElab'
          \ ? 'RtlTreeElab: no elaborated hierarchy. Check the top, project filelist and server version.'
          \ : l:name . ': no module defined in ' . fnamemodify(bufname(l:src_buf), ':t'))
    return
  endif
  if a:mode != 1
    let l:res.result.cv_root_is_top = s:root_is_top(l:uri)
  endif
  let s:last_command = l:cmd
  let s:last_source_buf = l:src_buf
  let s:last_align = a:align_override
  call s:show(l:res.result, l:src_buf, a:align_override, l:state, 0)
  call s:warn_problem(l:res.result)
endfunction

function! cavim#tree#refresh(...) abort
  if s:last_source_buf < 0 || !bufexists(s:last_source_buf) || !bufloaded(s:last_source_buf)
    call cavim#ui#warn('RtlTree: no source buffer')
    return
  endif
  let l:uri = cavim#lsp#buffer_uri(s:last_source_buf)
  if s:last_command ==# 'lazyverilog.rtlTreeElab' || getbufvar(s:last_source_buf, '&modified')
    call cavim#lsp#wait_parsed(s:last_source_buf)
  endif
  if !a:0
    call cavim#lsp#refresh_files(1)
  endif
  let l:state = a:0 ? a:1 : getbufvar(cavim#ui#find_buffer(s:tree_buf_name),
        \ 'cv_view', {'limits': {}, 'filter': ''})
  let l:cmd = s:last_command
  let l:res = cavim#lsp#execute(l:cmd, [l:uri] + cavim#tree#view_args(l:state))
  if !l:res.ok
    call cavim#ui#error('RtlTree: ' . l:res.error)
    return
  endif
  if type(l:res.result) != v:t_dict || empty(l:res.result)
    call cavim#ui#warn(l:cmd ==# 'lazyverilog.rtlTreeElab'
          \ ? 'RtlTreeElab: no elaborated hierarchy. Check the top, project filelist and server version.'
          \ : 'RtlTree: no hierarchy found')
    return
  endif
  let l:res.result.cv_root_is_top = getbufvar(cavim#ui#find_buffer(s:tree_buf_name), 'cavim_rtltree_root_is_top', 1)
  if !empty(l:state.filter) && !has_key(l:res.result, 'hits')
    call cavim#ui#warn('Tree filtering requires the D5 server')
    return
  endif
  call s:show(l:res.result, s:last_source_buf, s:last_align, l:state, 1)
  call s:warn_problem(l:res.result)
endfunction

" An error or a limit of the server ended the elaboration somewhere.
function! s:warn_problem(data) abort
  if !empty(get(a:data, 'problem', ''))
    call cavim#ui#warn('RtlTreeElab: incomplete, ' . a:data.problem)
  endif
endfunction

" :CvProjectSwitch switched the project of a:toml: a tree on the screen is marked as
" old until the server has read the new profile, which takes seconds in a big
" project.  An elaborated one stays marked: it needs a run of the elaborator,
" which nobody asked for.
function! cavim#tree#profile_changed(toml) abort
  let l:bnr = cavim#ui#find_buffer(s:tree_buf_name)
  if l:bnr < 0 || cavim#ui#window_for_buffer(l:bnr) <= 0 || !bufloaded(s:last_source_buf)
        \ || cavim#eda#find_toml(fnamemodify(bufname(s:last_source_buf), ':p')) !=# a:toml
    return
  endif
  let l:lines = getbufline(l:bnr, 1, '$')
  let l:lines[0] = substitute(l:lines[0], ' \[old profile.*', '', '') . ' [old profile, r: refresh]'
  call s:update(l:bnr, l:lines)
  call setbufvar(l:bnr, 'cv_snapshot', {})
  let s:switches += 1
  if s:last_command ==# 'lazyverilog.rtlTreeElab'
    return
  endif
  let l:uri = cavim#lsp#buffer_uri(s:last_source_buf)
  let l:state = getbufvar(l:bnr, 'cv_view')
  let l:asked = {'command': s:last_command, 'buf': s:last_source_buf, 'switches': s:switches, 'state': l:state, 'top': 1}
  try
    call cavim#lsp#functions().rpc_a('workspace/executeCommand',
          \ {'command': 'lazyverilog.rtlTreeReverse', 'arguments': [l:uri, 'view', 1]},
          \ {_srv, result, _error -> extend(l:asked, {'top': type(result) != v:t_dict || empty(get(result, 'children', []))})})
    call cavim#lsp#functions().rpc_a('workspace/executeCommand',
          \ {'command': s:last_command, 'arguments': [l:uri] + cavim#tree#view_args(l:state)},
          \ {_srv, result, _error -> s:show_new_profile(l:asked, result)})
  catch
  endtry
endfunction

" Not when something else was shown or asked for in the meantime.
function! s:show_new_profile(asked, tree) abort
  let l:bnr = cavim#ui#find_buffer(s:tree_buf_name)
  if type(a:tree) != v:t_dict || empty(a:tree) || a:asked.switches != s:switches
        \ || a:asked.command !=# s:last_command || a:asked.buf != s:last_source_buf || !bufloaded(a:asked.buf)
        \ || l:bnr < 0 || cavim#ui#window_for_buffer(l:bnr) <= 0 || getbufvar(l:bnr, 'cv_view') isnot a:asked.state
    return
  endif
  let a:tree.cv_root_is_top = a:asked.top
  call s:show(a:tree, a:asked.buf, s:last_align, a:asked.state, 1)
endfunction

function! cavim#tree#close() abort
  let l:bnr = bufnr('%')
  if bufname(l:bnr) ==# s:tree_buf_name || get(b:, 'cavim_rtltree', 0)
    close!
    return
  endif
  let l:found = cavim#ui#find_buffer(s:tree_buf_name)
  if l:found >= 0
    let l:winid = cavim#ui#window_for_buffer(l:found)
    if l:winid > 0
      call cavim#ui#close_window(l:winid)
    endif
  endif
endfunction

" ---------------------------------------------------------------------------
" Path handling
" ---------------------------------------------------------------------------

function! cavim#tree#path_mode() abort
  let l:cfg = cavim#config()
  let l:mode = get(get(l:cfg, 'rtltree', {}), 'path', 'project')
  if index(['cwd', 'project', 'tail', 'absolute'], l:mode) >= 0
    return l:mode
  endif
  if !s:path_mode_warned
    let s:path_mode_warned = 1
    call cavim#ui#warn('rtltree.path must be "cwd", "project", "tail" or '
          \ . '"absolute"; got ' . string(l:mode) . ', using "project"')
  endif
  return 'project'
endfunction

function! s:node_fname(file) abort
  return a:file =~# '^file://' ? cavim#lsp#fname_from_uri(a:file) : a:file
endfunction

function! s:path_key(path) abort
  return fnamemodify(a:path, ':p')
endfunction

" The path shown for a node's file (REVIEW 56).  Default "project": relative
" to the project root (the lazyverilog.toml directory), so it does not change
" with :cd and same-named files in different directories stay apart; a file
" outside the project shows as ~/... or a full path.  Jumps use the full
" path kept in the row data, never this text.
function! cavim#tree#display_path(file, mode) abort
  return s:display_path(a:file, a:mode, {})
endfunction

function! s:display_path(file, mode, cache) abort
  let l:path = s:node_fname(a:file)
  if a:mode ==# 'absolute'
    return l:path
  elseif a:mode ==# 'tail'
    return fnamemodify(l:path, ':t')
  elseif a:mode ==# 'project'
    let l:dir = fnamemodify(l:path, ':h')
    if has_key(a:cache, l:dir)
      let l:root = a:cache[l:dir]
    else
      let l:root = cavim#eda#find_toml(l:path)
      if !empty(l:root)
        let l:root = fnamemodify(l:root, ':p:h')
      endif
      let a:cache[l:dir] = l:root
    endif
    if !empty(l:root)
      let l:norm_root = fnamemodify(l:root, ':p')
      let l:norm_root = substitute(l:norm_root, '/\+$', '', '')
      let l:norm_path = fnamemodify(l:path, ':p')
      if stridx(l:norm_path, l:norm_root . '/') == 0
        return strpart(l:norm_path, len(l:norm_root) + 1)
      endif
    endif
    return fnamemodify(l:path, ':p:~')
  endif
  return fnamemodify(l:path, ':~:.')
endfunction

" ---------------------------------------------------------------------------
" Rendering
" ---------------------------------------------------------------------------

" Add nodes (the children of one node, a:depth levels down) and all below them
" to a:data, with their depth, and the rest of their rows to a:guides and
" a:folds.  A node with children starts a fold one level deeper than itself that
" holds just its descendants (REVIEW 54), so zc on "core" folds core's subtree
" and leaves its siblings visible.  One expression for each of thousands of
" nodes: a loop, with its lines, takes twice as long.
function! s:render(nodes, prefix, depth, data, guides, folds) abort
  let l:last = a:nodes[-1]
  let [l:tee, l:elbow] = a:depth ? [a:prefix . '├─ ', a:prefix . '└─ '] : ['', '']
  let [l:below, l:below_last] = a:depth ? [a:prefix . '│  ', a:prefix . '   '] : ['', '']
  call map(copy(a:nodes), '[add(a:guides, v:val is l:last ? l:elbow : l:tee),'
        \ . 'add(a:data, extend({"depth": a:depth, "loaded": len(get(v:val, "children", []))}, v:val)),'
        \ . 'a:data[-1].loaded ? [add(a:folds, ">" . (a:depth + 1)), s:render(v:val.children,'
        \ .   'v:val is l:last ? l:below_last : l:below, a:depth + 1, a:data, a:guides, a:folds)]'
        \ . ' : add(a:folds, a:depth)]')
endfunction

" What every row needs to know: the text for each file, for the instance name
" and for a node whose children are missing.
function! s:style(nodes, opts) abort
  let l:files = {'': ''}
  for l:file in uniq(sort(map(copy(a:nodes), 'v:val.file')))
    let l:files[l:file] = a:opts.show_file && l:file !=# ''
          \ ? '[' . s:display_path(l:file, a:opts.path_mode, a:opts.path_cache) . ']' : ''
  endfor
  return {'files': l:files, 'inst': a:opts.show_instance_name, 'truncated': a:opts.elab ? '<incomplete>' : '<truncated>'}
endfunction

" The parts of the row of node n.
function! s:row(n, guide, style) abort
  return {'guide': a:guide, 'name': a:n.name, 'file': a:style.files[a:n.file],
        \ 'inst': a:style.inst && a:n.inst !=# '' && a:n.inst !=# a:n.name ? '(' . a:n.inst . ')' : '',
        \ 'marker': (has_key(a:n, 'recursive') ? '<recursive>' : has_key(a:n, 'truncated') ? a:style.truncated : '')
        \   . (a:n.remaining ? '[+' . a:n.remaining . ']' : '')}
endfunction

" The rows of nodes.  Unaligned ones, which need nothing of each other, are
" s:layout_lines() of s:row() in one expression: no call and no Dict for each of
" thousands of rows.
function! s:lines(nodes, guides, style, align) abort
  if a:align
    return s:layout_lines(map(copy(a:nodes), 's:row(v:val, a:guides[v:key], a:style)'), 1)
  endif
  let [l:files, l:inst, l:truncated] = [map(copy(a:style.files), 'empty(v:val) ? "" : "  " . v:val'), a:style.inst, '  ' . a:style.truncated]
  return map(copy(a:nodes), {i, n -> a:guides[i] . n.name
        \ . (l:inst && n.inst !=# '' && n.inst !=# n.name ? ' (' . n.inst . ')' : '') . l:files[n.file]
        \ . (has_key(n, 'recursive') ? '  <recursive>' : has_key(n, 'truncated') ? l:truncated : n.remaining ? '  ' : '')
        \ . (n.remaining ? '[+' . n.remaining . ']' : '')})
endfunction

function! s:layout_lines(rows, align) abort
  let l:inst = max(map(copy(a:rows), 'strdisplaywidth(v:val.inst)'))
  if !a:align || !l:inst
    let l:name = a:align ? max(map(copy(a:rows), 'strdisplaywidth(v:val.guide . v:val.name)')) : 0
    return map(copy(a:rows), {_, r -> r.inst ==# '' && r.file ==# '' && r.marker ==# '' ? r.guide . r.name
          \ : printf('%-*S', l:name, r.guide . r.name) . (r.inst ==# '' ? '' : ' ' . r.inst)
          \   . (r.file ==# '' ? '' : '  ' . r.file) . (r.marker ==# '' ? '' : '  ' . r.marker)})
  endif
  let l:name = max(map(copy(a:rows), 'strdisplaywidth(v:val.guide . v:val.name)'))
  return map(copy(a:rows), {_, r -> r.file ==# '' && r.marker ==# ''
        \ ? (r.inst ==# '' ? r.guide . r.name : printf('%-*S %s', l:name, r.guide . r.name, r.inst))
        \ : printf('%-*S %-*S', l:name, r.guide . r.name, l:inst, r.inst)
        \   . (r.file ==# '' ? '' : '  ' . r.file) . (r.marker ==# '' ? '' : '  ' . r.marker)})
endfunction

" [group, start_byte, end_byte] (0-based, end exclusive) of the parts of row in
" its line, for the rows on the screen.
function! s:spans(row, line) abort
  let l:guide = strlen(a:row.guide)
  let l:at = l:guide + strlen(a:row.name)
  let l:spans = [['CavimRtlTreeGuide', 0, l:guide], ['CavimRtlTreeModule', l:guide, l:at]]
  if a:row.inst !=# ''
    let l:inst = stridx(a:line, a:row.inst, l:at)
    call add(l:spans, ['CavimRtlTreeInstance', l:inst, l:inst + strlen(a:row.inst)])
  endif
  let l:end = strlen(a:line)
  if a:row.marker !=# ''
    call add(l:spans, ['CavimRtlTreeMarker', l:end - strlen(a:row.marker), l:end])
    let l:end -= strlen(a:row.marker) + 2
  endif
  if a:row.file !=# ''
    call add(l:spans, ['CavimRtlTreeFile', l:end - strlen(a:row.file), l:end])
  endif
  return filter(l:spans, 'v:val[2] > v:val[1]')
endfunction

" Returns [lines, spans of each].
function! cavim#tree#layout(rows, align) abort
  let l:lines = s:layout_lines(a:rows, a:align)
  return [l:lines, map(copy(l:lines), 's:spans(a:rows[v:key], v:val)')]
endfunction

function! s:stats(node, depth) abort
  let l:rows = 1
  let l:max_depth = a:depth
  for l:child in get(a:node, 'children', [])
    let [l:cr, l:cd] = s:stats(l:child, a:depth + 1)
    let l:rows += l:cr
    let l:max_depth = max([l:max_depth, l:cd])
  endfor
  return [l:rows, l:max_depth]
endfunction

" Asked twice for every row: only looks up what s:render() found.
function! cavim#tree#foldexpr() abort
  return get(get(b:, 'cv_folds', []), v:lnum - 1, '0')
endfunction

" A closed node keeps its own row text, with the number of rows folded.
function! cavim#tree#foldtext() abort
  return getline(v:foldstart) . '  (+' . (v:foldend - v:foldstart) . ')'
endfunction

" Width for the tree window (REVIEW 55): the widest row, so module, instance
" and file are all readable, but at most half of the screen.
function! cavim#tree#width(lines) abort
  let l:want = max(map(copy(a:lines), 'strdisplaywidth(v:val)')) + 2
  return max([min([30, l:want]), min([l:want, &columns / 2])])
endfunction

function! s:key(lnum) abort
  return get(get(b:cavim_rtltree_line_data, a:lnum - 1, {}), 'key', '')
endfunction

" Remember identities, not offsets. A new sibling can move both anchors.
function! s:capture() abort
  let l:view = winsaveview()
  let l:saved = {'view': l:view, 'cursor': s:key(l:view.lnum),
        \ 'top': s:key(l:view.topline), 'closed': [], 'enabled': &l:foldenable}
  let l:i = 4
  while l:i <= line('$')
    if foldclosed(l:i) == l:i
      call add(l:saved.closed, s:key(l:i))
      let l:i = foldclosedend(l:i) + 1
    else
      let l:i += 1
    endif
  endwhile
  return l:saved
endfunction

function! s:restore(saved) abort
  setlocal foldmethod=expr foldexpr=cavim#tree#foldexpr() foldlevel=99 foldenable
  normal! zR
  if empty(a:saved)
    call cursor(1, 1)
    normal! zt
    return
  endif
  let l:by_key = {}
  let l:i = 4
  for l:d in b:cavim_rtltree_line_data[3:]
    let l:by_key[l:d.key] = l:i
    let l:i += 1
  endfor
  for l:key in a:saved.closed
    let l:n = get(l:by_key, l:key, 0)
    if l:n && b:cavim_rtltree_line_data[l:n - 1].loaded
      execute l:n . 'foldclose'
    endif
  endfor
  let &l:foldenable = a:saved.enabled
  let l:view = copy(a:saved.view)
  let l:view.lnum = get(l:by_key, a:saved.cursor, min([line('$'), l:view.lnum]))
  let l:view.topline = get(l:by_key, a:saved.top, min([l:view.lnum, l:view.topline]))
  call winrestview(l:view)
endfunction

" Patch only the changed middle. Non-text changes (definition line, file
" metadata, hidden instance names) must still replace the navigation data.
function! s:update(bnr, lines) abort
  let l:old = getbufline(a:bnr, 1, '$')
  if l:old ==# a:lines
    return
  endif
  call setbufvar(a:bnr, '&readonly', 0)
  call setbufvar(a:bnr, '&modifiable', 1)
  try
    call cavim#lsp#replace_changed_lines(a:bnr, l:old, a:lines)
  finally
    call setbufvar(a:bnr, '&modified', 0)
    call setbufvar(a:bnr, '&modifiable', 0)
    call setbufvar(a:bnr, '&readonly', 1)
  endtry
endfunction

" Submit one match per group in this window, never one RPC per span.
" Include a screen of lookahead and step over closed folds.
function! cavim#tree#paint() abort
  if !exists('b:cv_guides') || !get(b:, 'cavim_rtltree', 0)
    return
  endif
  let l:rows = []
  let l:i = max([4, line('w0')])
  while l:i <= line('$') && len(l:rows) < 2 * winheight(0)
    call add(l:rows, l:i)
    let l:i = max([l:i, foldclosedend(l:i)]) + 1
  endwhile
  if get(w:, 'cv_painted', []) ==# l:rows && get(w:, 'cavim_matches_buf', -1) == bufnr('%')
    return
  endif
  let w:cv_painted = l:rows
  let l:groups = {'CavimRtlTreeTitle': [1], 'CavimKeyGuide': [2, 3]}
  let l:current = []
  for l:i in l:rows
    let l:row = s:row(b:cavim_rtltree_line_data[l:i - 1], b:cv_guides[l:i - 4], b:cv_row_style)
    for [l:g, l:start, l:end] in s:spans(l:row, getline(l:i))
      if !has_key(l:groups, l:g)
        let l:groups[l:g] = []
      endif
      call add(l:groups[l:g], [l:i, l:start + 1, l:end - l:start])
    endfor
    let l:file = b:cavim_rtltree_line_data[l:i - 1].file
    if !empty(l:file) && get(b:, 'cv_current', '') ==# s:path_key(s:node_fname(l:file))
      call add(l:current, l:i)
    endif
  endfor
  call cavim#ui#clear_matches(win_getid())
  for [l:g, l:positions] in items(l:groups)
    call cavim#ui#match_pos(win_getid(), l:g, l:positions)
  endfor
  if !empty(l:current)
    call cavim#ui#match_pos(win_getid(), 'CursorLine', l:current, 5)
  endif
endfunction

function! s:show(tree, src_buf, align_override, state, refresh) abort
  let l:cfg = cavim#config()
  let l:bnr = cavim#ui#scratch_buffer(s:tree_buf_name)
  let l:tree_win = cavim#ui#window_for_buffer(l:bnr)
  let l:style = [l:cfg.rtltree, getcwd(), a:align_override]
  if a:refresh && l:tree_win > 0 && getbufvar(l:bnr, 'cv_snapshot', {}) ==# a:tree
        \ && getbufvar(l:bnr, 'cv_style', []) ==# l:style
        \ && getbufvar(l:bnr, 'cv_view', {}).filter ==# a:state.filter
    return
  endif
  let l:elab = s:last_command ==# 'lazyverilog.rtlTreeElab'
  let l:opts = {
        \ 'elab': l:elab,
        \ 'show_instance_name': get(a:tree, 'show_instance_name', 1),
        \ 'show_file': get(a:tree, 'show_file', 1),
        \ 'path_mode': cavim#tree#path_mode(),
        \ 'path_cache': {},
        \ }
  if !l:elab && type(l:cfg.rtltree.show_instance_name) == v:t_number
    let l:opts.show_instance_name = l:cfg.rtltree.show_instance_name
  endif
  if type(l:cfg.rtltree.show_file) == v:t_number
    let l:opts.show_file = l:cfg.rtltree.show_file
  endif
  let l:align = a:align_override
  if l:align is v:null
    let l:align = get(l:cfg.rtltree, 'align', 0) ? 1 : 0
  endif

  if has_key(a:tree, 'total')
    let [l:instance_rows, l:max_depth] = [a:tree.total, a:tree.levels - 1]
  else
    let [l:instance_rows, l:max_depth] = s:stats(a:tree, 0)
  endif
  let l:title = l:elab ? 'RtlTreeElab' : 'RtlTree'
  if l:elab && !get(a:tree, 'cv_root_is_top', 1)
    let l:toml = cavim#eda#find_toml(fnamemodify(bufname(a:src_buf), ':p'))
    let l:top = empty(l:toml) ? '' : cavim#eda#read_design(l:toml).top
    let l:title .= ' [submodule defaults' . (empty(l:top) || l:top ==# get(a:tree, 'name', '') ? ''
          \ : '; whole tree: in ' . l:top) . ']'
  endif
  " What is not in the tree is not found in it either.
  let l:part = !empty(get(a:tree, 'problem', ''))
  if !empty(a:state.filter)
    let l:title .= printf(' [%s: %d hits%s]', a:state.filter, a:tree.hits, l:part ? ' in an incomplete tree' : '')
  elseif l:part
    let l:title .= ' [incomplete]'
  endif
  let l:lines = [
        \ printf('%s (Depth: %d / Instance: %d)', l:title, l:max_depth + 1, l:instance_rows),
        \ 'Keys (Ctrl-W l first): [Enter] jump  [q] exit  [r] refresh',
        \ '[Y] copy path  [o] split  [v] vsplit  [t] tab',
        \ ]
  if has_key(a:tree, 'total') && (a:tree.total > 256 || !empty(a:state.filter))
    let l:lines[2] = '[+] load more  [f] filter  [F] clear filter  ' . l:lines[2]
  endif
  let [l:data, l:guides, l:folds] = [[], [], ['0', '0', '0']]
  call s:render([a:tree], '', 0, l:data, l:guides, l:folds)
  if !has_key(a:tree, 'key')
    " A server without pages does not name the nodes.
    call map(l:data, 'extend(v:val, {"key": string(v:key), "remaining": 0}, "keep")')
  endif
  let l:row_style = s:style(l:data, l:opts)
  let l:tree_lines = s:lines(l:data, l:guides, l:row_style, l:align)
  call extend(l:lines, l:tree_lines)
  call cavim#ui#define_highlights()
  let l:saved = {}
  if has_key(a:state, 'restore')
    let l:saved = remove(a:state, 'restore')
  elseif a:refresh && l:tree_win > 0 && getbufvar(l:bnr, 'cv_view', {}).filter ==# a:state.filter
    call win_execute(l:tree_win, 'let w:cv_saved = s:capture()')
    let l:saved = getwinvar(l:tree_win, 'cv_saved')
  endif
  call setbufvar(l:bnr, 'cv_view', a:state)
  call setbufvar(l:bnr, 'cv_snapshot', a:tree)
  call setbufvar(l:bnr, 'cv_style', deepcopy(l:style))
  call setbufvar(l:bnr, 'cv_guides', l:guides)
  call setbufvar(l:bnr, 'cv_row_style', l:row_style)
  call setbufvar(l:bnr, 'cv_folds', l:folds)
  call s:update(l:bnr, l:lines)
  call setbufvar(l:bnr, 'cavim_rtltree_line_data',
        \ [{'guide': 1}, {'guide': 1}, {'guide': 1}] + l:data)
  call setbufvar(l:bnr, 'cavim_rtltree', 1)
  call setbufvar(l:bnr, 'cavim_rtltree_source_buf', a:src_buf)
  call setbufvar(l:bnr, 'cavim_rtltree_command', s:last_command)
  call setbufvar(l:bnr, 'cavim_rtltree_align', a:align_override)
  call setbufvar(l:bnr, 'cavim_rtltree_root_is_top', get(a:tree, 'cv_root_is_top', 1))

  let l:tree_win = cavim#ui#window_for_buffer(l:bnr)
  if l:tree_win < 0
    let l:src_win = win_getid()
    let l:tree_win = cavim#ui#show_in_split(l:bnr, 'right')
    execute 'vertical resize' cavim#tree#width(l:tree_lines)
    call win_gotoid(l:src_win)
  else
    let l:src_win = win_getid() == l:tree_win
          \ ? getbufvar(l:bnr, 'cavim_rtltree_source_winid', -1) : win_getid()
    " Rows got wider (alignment on, deeper tree): grow, never shrink a
    " width the user chose.
    let l:w = cavim#tree#width(l:tree_lines)
    if l:w > winwidth(l:tree_win)
      call win_execute(l:tree_win, 'vertical resize ' . l:w)
    endif
  endif
  call setbufvar(l:bnr, 'cavim_rtltree_source_winid', l:src_win)
  call setwinvar(l:tree_win, 'cv_saved', l:saved)
  call win_execute(l:tree_win, 'setlocal nonumber norelativenumber nowrap nolist nospell cursorline winfixwidth'
        \ . ' foldtext=cavim#tree#foldtext() fillchars+=fold:\ ')
  call s:set_tree_maps(l:tree_win)
  call win_execute(l:tree_win, 'call s:restore(w:cv_saved) | unlet! w:cv_saved w:cv_painted | call cavim#tree#paint()')
  augroup cavim_tree_view
    autocmd!
    execute 'autocmd BufWinEnter,CursorMoved <buffer=' . l:bnr . '> call cavim#tree#paint()'
    autocmd WinScrolled,WinResized * call s:viewport()
  augroup END
  silent! redraw
endfunction

function! s:viewport() abort
  for l:win in get(v:event, 'windows', keys(v:event))
    if l:win !=# 'all' && getwinvar(str2nr(l:win), '&buftype') ==# 'nofile'
          \ && getbufvar(winbufnr(str2nr(l:win)), 'cavim_rtltree', 0)
      call win_execute(str2nr(l:win), 'call cavim#tree#paint()')
    endif
  endfor
endfunction

function! s:set_tree_maps(winid) abort
  let l:maps = [
        \ ['+', ':call cavim#tree#more()<CR>'],
        \ ['f', ':call cavim#tree#filter(0)<CR>'],
        \ ['F', ':call cavim#tree#filter(1)<CR>'],
        \ ['K', ':CvWidth<CR>'],
        \ ['<CR>', ':call cavim#tree#jump("")<CR>'],
        \ ['<2-LeftMouse>', ':call cavim#tree#jump("")<CR>'],
        \ ['o', ':call cavim#tree#jump("split")<CR>'],
        \ ['v', ':call cavim#tree#jump("vsplit")<CR>'],
        \ ['t', ':call cavim#tree#jump("tabedit")<CR>'],
        \ ['r', ':call cavim#tree#refresh()<CR>'],
        \ ['q', ':call cavim#tree#close()<CR>'],
        \ ['Y', ':call cavim#lsp#browse("cavim#instpath#tree_yank")<CR>'],
        \ ]
  for l:m in l:maps
    call win_execute(a:winid,
          \ 'nnoremap <buffer> <silent> ' . l:m[0] . ' ' . l:m[1])
  endfor
endfunction

" ---------------------------------------------------------------------------
" Jumping / selection sync
" ---------------------------------------------------------------------------

function! cavim#tree#jump(split) abort
  if !get(b:, 'cavim_rtltree', 0)
    return
  endif
  let l:data = get(b:, 'cavim_rtltree_line_data', [])
  let l:d = get(l:data, line('.') - 1, {})
  if empty(l:d) || empty(get(l:d, 'file', ''))
    call cavim#ui#warn('no definition for this node')
    return
  endif
  let l:file = s:node_fname(l:d.file)
  let l:line = get(l:d, 'line', 0)
  let l:col = get(l:d, 'col', 0)
  let l:path = index(['lazyverilog.rtlTree', 'lazyverilog.rtlTreeElab'], get(b:, 'cavim_rtltree_command', '')) >= 0
        \ ? cavim#instpath#tree_path(l:data, line('.') - 1) : ''
  let l:source = get(b:, 'cavim_rtltree_command', '') ==# 'lazyverilog.rtlTree'
  let l:module = l:d.name

  " Open it from the source window, also after an earlier jump showed
  " another file there or :cd changed directory (REVIEW 56); never in the
  " tree window itself.
  let l:tree = win_getid()
  let l:target = getbufvar('%', 'cavim_rtltree_source_winid', -1)
  if l:target == l:tree || win_id2win(l:target) == 0
    let l:src_buf = get(b:, 'cavim_rtltree_source_buf', -1)
    let l:wins = l:src_buf > 0 ? filter(win_findbuf(l:src_buf), 'win_id2tabwin(v:val)[0] == tabpagenr()') : []
    let l:target = empty(l:wins) ? win_getid(winnr('#')) : l:wins[0]
  endif
  if l:target == l:tree || win_id2win(l:target) == 0
    leftabove vnew
  else
    call win_gotoid(l:target)
  endif
  let l:from = win_getid()
  call cavim#ui#open_file(l:file, empty(a:split) ? 'edit' : a:split)
  " The window of the next jump: the one the file is in now, also when it did
  " not replace a modified buffer.  o, v and t open one more each time.
  call setbufvar(cavim#ui#find_buffer(s:tree_buf_name), 'cavim_rtltree_source_winid',
        \ empty(a:split) ? win_getid() : l:from)
  call s:place_cursor(l:line, l:col)
  " Remember which instance this window shows (RTL-C, RTL-I).
  if l:path !=# ''
    call cavim#instpath#remember(win_getid(), bufnr('%'), l:module, l:path, l:source)
  endif
endfunction

function! s:place_cursor(line, col) abort
  if a:line > 0
    call cursor(a:line, max([a:col, 0]) + 1)
    normal! zvzz
  endif
endfunction

" Highlight the tree row matching the buffer that just became current.
function! cavim#tree#sync() abort
  let l:bnr = cavim#ui#find_buffer(s:tree_buf_name)
  if l:bnr < 0
    return
  endif
  let l:win = cavim#ui#window_for_buffer(l:bnr)
  if l:win < 0
    return
  endif
  if &buftype ==# ''
    call setbufvar(l:bnr, 'cv_current', s:path_key(cavim#lsp#fname_from_uri(cavim#lsp#buffer_uri())))
    call win_execute(l:win, 'unlet! w:cv_painted | call cavim#tree#paint()')
  endif
endfunction

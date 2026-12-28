" D2: never search the waveform by suffix. The project decides the instance,
" and only the active FSDB can tell us whether the signal was dumped.
let s:id = '[A-Za-z_][A-Za-z0-9_$]*'
let s:part = s:id . '\%(\[-\=\d\+\]\)*'
let s:scope = '^/' . s:part . '\%(/' . s:part . '\)*$'
let s:select = '\%(\[-\=\d\+\%(:-\=\d\+\)\=\]\)'
let s:signal = '^' . s:id . s:select . '*$'
" The signal part of a full path. A struct member has dots: bus.key[1].q[3:0].
let s:leaf = '^' . s:part . '\%(\.' . s:part . '\)*' . s:select . '\=$'

function! s:project_index(uri, item) abort
  let l:idx = cavim#instpath#index(a:uri, a:item)
  if has_key(l:idx, 'error')
    throw 'Wave: ' . l:idx.error
  endif
  return l:idx
endfunction

" Where the hierarchy in index has a gap that matters for module, whose
" instances found are paths: below the tops the project names, without them
" below those that have some, or in the way of finding any.  What cannot be
" elaborated below another top, a library module that nothing instantiates,
" matters to nobody.  (After a stop the instances below all tops are missing.)
function! s:gaps(index, module, tops, paths) abort
  let l:roots = copy(a:tops)
  if empty(l:roots)
    let l:roots = cavim#instpath#roots(a:paths + map(filter(copy(a:index.groups), 'v:val.module_name ==# a:module'), 'v:val.modules[0]'))
  endif
  return filter(a:index.not_elaborated + a:index.unresolved, 'empty(l:roots) || empty(v:val.path)'
        \ . ' || v:val.reason =~# "^stopped after" || index(l:roots, matchstr(v:val.path, "^[^.]*")) >= 0')
endfunction

function! s:choose(uri, module, index) abort
  let l:was = get(w:, 'cavim_inst_path', {})
  if get(l:was, 'bufnr', -1) == bufnr('%') && l:was.module ==# a:module
    let l:known = cavim#instpath#known(a:uri, a:module)
    if empty(l:known)
      throw 'Wave: instance not found in current elaboration: ' . l:was.path
    endif
    return cavim#instpath#choose(a:module, l:known, 'Add signal from which instance?')
  endif
  let l:found = cavim#instpath#find(a:uri, a:module, a:index)
  let l:paths = l:found.paths
  let l:gaps = l:found.complete ? [] : s:gaps(a:index, a:module, l:found.tops, l:paths)
  let l:why = empty(l:gaps) ? '' : (empty(l:gaps[0].path) ? 'the design' : l:gaps[0].path) . ': ' . l:gaps[0].reason
  " (Of what is not read yet nobody knows whose it is.)
  if !l:found.complete && (a:index.parsing || match(a:index.unresolved, 'still being indexed') >= 0)
    throw 'Wave: try again soon, or specify the full TOP.instance.signal: the project is still being indexed'
  elseif !l:found.complete && empty(l:paths)
    throw 'Wave: specify the full TOP.instance.signal: the hierarchy with ' . a:module . ' is incomplete'
          \ . (empty(l:why) ? '' : ', ' . l:why)
  endif
  if empty(l:paths)
    throw 'Wave: no instance of ' . a:module . (empty(l:found.others) ? ''
          \ : ' in ' . join(l:found.tops, ', ') . ', only in ' . join(cavim#instpath#roots(l:found.others)[:4], ', '))
          \ . '. Check the filelist' . (empty(l:found.others) ? '' : ', [design] top and eda.wave_scope')
          \ . ' or use :CvTreeElab'
  endif
  " (Asked for a single one too, when there may be others.)
  let l:n = len(l:paths) == 1 && empty(l:gaps) ? 0 : cavim#ui#select(l:paths, 'Add signal from which instance?'
        \ . (empty(l:gaps) ? '' : ' (there may be more: ' . l:why . ')'))
  return l:n < 0 ? '' : l:paths[l:n]
endfunction

function! s:cursor() abort
  " <cword> can skip punctuation and pick the next token. Never turn a
  " named port or a hierarchical member into a same-named local net.
  let l:line = getline('.')
  let l:pos = col('.') - 1
  if l:line[l:pos] !~# '[a-zA-Z0-9_$]'
    return ''
  endif
  let l:start = match(strpart(l:line, 0, l:pos), '[a-zA-Z0-9_$]*$')
  if strpart(l:line, 0, l:start) =~# '[.:\\`]\s*$'
    throw 'Wave: specify a full instance.signal path for a qualified name'
  endif
  let l:text = strpart(l:line, l:start)
  return matchstr(l:text, '\C^' . s:id . '\%(\[-\=\d\+\%(:-\=\d\+\)\=\]\)\=')
endfunction

" The instance a request is about, and the name asked for in it. An explicit
" name may continue below the instance: generate blocks, struct members.
" With a second argument a struct member of a local signal is a name too.
function! s:locate(arg, ...) abort
  let l:parts = split(a:arg, '\.', 1)
  if empty(l:parts) || l:parts[-1] !~# s:signal
    throw 'Wave: select a signal or specify TOP.instance.signal'
  endif
  let l:explicit = len(l:parts) > 1
  let l:module = cavim#instpath#cursor_module()
  if !l:explicit && empty(l:module)
    throw 'Wave: place the cursor inside a module'
  endif
  if !empty(filter(l:parts[:-2], 'v:val !~# "^" . s:part . "$"'))
    throw 'Wave: invalid instance path'
  endif
  let l:uri = cavim#lsp#buffer_uri()
  let l:idx = s:project_index(l:uri, l:explicit ? l:parts[0] : l:module)
  if l:explicit && a:0 && !empty(l:module) && search('\C\<' . matchstr(l:parts[0], '^\w*') . '\>', 'nw')
        \ && empty(filter(copy(l:idx.roots), 'v:val.module_name ==# l:parts[0]'))
    " Not a top: a member of a signal here (bus.valid) or in a generate block.
    let l:explicit = 0
    let l:idx = s:project_index(l:uri, l:module)
  endif
  let l:path = l:explicit ? join(l:parts[:-2], '.') : s:choose(l:uri, l:module, l:idx)
  if empty(l:path)
    return {}
  endif
  let l:root = matchstr(l:path, '^[^.]*')
  if len(filter(copy(l:idx.roots), 'v:val.module_name ==# l:root')) != 1
    throw 'Wave: unknown or ambiguous RTL top ' . l:root . '. Check the project hierarchy'
  endif
  " Refuse a bad mapping before anything is asked for.
  call s:map_scope(l:root, [])
  return {'uri': l:uri, 'module': l:module, 'path': l:path,
        \ 'name': l:explicit ? l:parts[-1] : a:arg, 'local': !l:explicit}
endfunction

function! s:ask(uri, path, kind, ranges) abort
  let l:r = cavim#lsp#execute('lazyverilog.waveSignals', [a:uri, a:path, a:kind, a:ranges])
  if !l:r.ok || type(l:r.result) != v:t_dict
    throw 'Wave: requires D3 server and a unique compilation group'
  endif
  if has_key(l:r.result, 'error')
    throw 'Wave: ' . l:r.result.error
  endif
  return l:r.result
endfunction

" [scope, signal] in the waveform, for a full RTL path that ends in leaf.
function! s:wave_path(path, leaf) abort
  let l:parts = split(strpart(a:path, 0, len(a:path) - len(a:leaf) - 1), '\.', 1)
  if empty(l:parts) || a:leaf !~# s:leaf
    throw 'Wave: unsupported name ' . a:path
  endif
  return [s:map_scope(l:parts[0], l:parts[1:]), a:leaf]
endfunction

" Public for callers that need to resolve a path without touching Verdi.
function! cavim#wave#target(arg) abort
  call listener_flush(bufnr('%'))
  let l:at = s:locate(empty(a:arg) ? 'cursor' : a:arg, 1)
  if empty(l:at)
    return {}
  endif
  let l:r = {'signals': []}
  if empty(a:arg)
    " What slang binds at the cursor: also a signal of a generate block, a
    " struct member, another instance's signal in a hierarchical name, or the
    " port of `.port(...)`.
    for l:kind in ['@cursor', '@port']
      let l:r = s:ask(l:at.uri, l:at.path, l:kind, printf('%d %d %d', line('.'), col('.'), col('.')))
      if !empty(l:r.signals)
        break
      endif
    endfor
  endif
  if empty(l:r.signals)
    let l:name = empty(a:arg) ? s:cursor() : l:at.name
    if l:name !~# s:leaf
      throw 'Wave: select a signal or specify TOP.instance.signal'
    endif
    try
      let l:r = s:ask(l:at.uri, l:at.path . '.' . l:name, l:at.local ? '@local' : '@path', '')
    catch /^Wave: \%(instance not found\|no signal\)/
      if l:at.local && l:name =~# '\.'
        throw 'Wave: unknown or ambiguous RTL top or signal ' . matchstr(l:name, '^[^.]*') . '. Check the project hierarchy'
      endif
      throw v:exception
    endtry
  endif
  let l:i = len(l:r.signals) == 1 ? 0
        \ : cavim#ui#select(copy(l:r.signals), 'Add which one? (one per generate block)')
  if l:i < 0
    return {}
  endif
  let [l:scope, l:signal] = s:wave_path(l:r.signals[l:i], l:r.leaves[l:i])
  return {'instance': l:at.local ? l:at.path : strpart(l:r.signals[l:i], 0, len(l:r.signals[l:i]) - len(l:signal) - 1),
        \ 'scope': l:scope, 'signal': l:signal, 'local': l:at.local}
endfunction

" The instance for a whole group, selection or state machine.
function! s:instance(arg) abort
  let l:at = s:locate(a:arg)
  if empty(l:at)
    return {}
  endif
  let l:inst = get(cavim#width#query(l:at.uri, [l:at.path]), l:at.path, {})
  if empty(l:inst) || (l:at.local && l:inst.module !=# l:at.module)
    throw 'Wave: instance not found in current elaboration: ' . l:at.path
  endif
  return {'instance': l:at.path, 'signal': l:at.name, 'local': l:at.local}
endfunction

function! s:map_scope(root, parts) abort
  let l:map = cavim#eda#config(cavim#eda#find_toml(expand('%:p'))).wave_scope
  if type(l:map) != v:t_dict
    throw 'Wave: eda.wave_scope must map RTL tops to absolute FSDB scopes'
  endif
  let l:scope = get(l:map, a:root, '/' . a:root)
  if type(l:scope) != v:t_string || l:scope !~# s:scope
    throw 'Wave: invalid eda.wave_scope for ' . a:root . '. Expected /tb/dut'
  endif
  let l:scope .= empty(a:parts) ? '' : '/' . join(a:parts, '/')
  if l:scope !~# s:scope
    throw 'Wave: unsupported scope ' . l:scope
  endif
  return l:scope
endfunction

" The waves written last, where a simulation is likely to have been started.
function! s:newest_fsdb() abort
  let l:p = cavim#eda#project()
  let l:best = ''
  for l:dir in has_key(l:p, 'error') ? [getcwd()] : uniq(sort([getcwd(), l:p.root, cavim#eda#cwd(l:p)]))
    let l:dir = cavim#eda#glob_dir(l:dir)
    for l:f in glob(l:dir . '/*.fsdb', 1, 1) + glob(l:dir . '/*/*.fsdb', 1, 1)
      if empty(l:best) || getftime(l:f) > getftime(l:best)
        let l:best = l:f
      endif
    endfor
  endfor
  return empty(l:best) ? 'FILE.fsdb' : fnamemodify(l:best, ':~:.')
endfunction

function! s:session() abort
  if !cavim#verdi#connected()
    throw cavim#verdi#running() && !get(cavim#verdi#state(), 'closing', 0) ? 'Wave: Verdi is still starting'
          \ : 'Wave: start :Verdi -ssf ' . s:newest_fsdb() . ' first'
  endif
  let l:v = cavim#verdi#state()
  let l:p = cavim#eda#project()
  if has_key(l:p, 'error') || l:p.root !=# l:v.root || l:p.filelist !=# l:v.filelist
    throw 'Wave: different Verdi project. Use :VerdiClose and reopen with -ssf'
  endif
endfunction

" `:Verdi -ssf FILE` while Verdi is already connected: open FILE in nWave.
function! cavim#wave#open(args) abort
  let l:args = split(a:args)
  let l:i = index(l:args, '-ssf')
  if l:i < 0 || l:i + 1 >= len(l:args)
    return 1
  endif
  let l:v = cavim#verdi#state()
  let l:name = l:args[l:i + 1]
  let l:dirs = [getcwd(), l:v.root, get(l:v, 'cwd', l:v.root)]
  let l:file = cavim#verdi#wave_file(l:name, l:dirs)
  if empty(l:file) || l:file =~# '[{}\\]'
    call cavim#ui#warn('Verdi: cannot open ' . (empty(l:file) ? l:name . cavim#verdi#looked_in(l:name, l:dirs) : l:file))
    return 0
  endif
  let l:r = cavim#verdi#send('cv_wave_open {' . l:file . '}')
  if !l:r.ok
    call cavim#ui#warn('Verdi: ' . l:r.result)
    return 0
  endif
  let l:v.wave_seen = 1
  call cavim#ui#echo('Verdi: ' . l:r.result, 'None')
  return 1
endfunction

" Verdi answers a few seconds before it has loaded the -ssf file: wait for
" the first waveform (up to 20 s), not for one the user closed later.
function! s:send(cmd) abort
  let l:v = cavim#verdi#state()
  let l:t = reltime()
  while 1
    let l:r = cavim#verdi#send(a:cmd)
    if l:r.ok || l:r.result !~# 'no nWave window\|no active nWave window\|no active waveform database'
      let l:v.wave_seen = 1
      return l:r
    endif
    if get(l:v, 'wave_seen', 0) || join(get(l:v, 'cmd', [])) !~# ' -ssf\>' || reltimefloat(reltime(l:t)) > 20
      return l:r
    endif
    sleep 200m
  endwhile
endfunction

function! cavim#wave#run(arg) abort
  try
    call s:session()
    let l:t = cavim#wave#target(a:arg)
    if empty(l:t)
      return 0
    endif
    " Only validated identifiers and numeric selects enter these Tcl words.
    let l:r = s:send('cv_wave_add {' . l:t.scope . '} {' . l:t.signal . '}')
    if !l:r.ok
      throw 'Wave: ' . l:r.result
    endif
    if l:t.local
      call cavim#instpath#remember(win_getid(), bufnr('%'), cavim#instpath#cursor_module(), l:t.instance)
    endif
    call cavim#ui#echo('CvWave: ' . substitute(l:r.result, ' in \zs/.*$', '\=fnamemodify(submatch(0), ":~:.")', ''), 'None')
    return 1
  catch /^Wave:/
    call cavim#ui#warn('Cv' . v:exception)
    return 0
  endtry
endfunction

" Vim's Visual marks are byte columns. Pass one inclusive interval per line
" so a rectangular selection does not pick up text between the columns.
function! s:ranges(first, last) abort
  let l:rows = []
  if line("'<") == a:first && line("'>") == a:last && !empty(visualmode())
    if visualmode() !=# 'V' && (col("'<") > strlen(getline(a:first)) + 1
          \ || col("'>") > strlen(getline(a:last)) + 1)
      throw 'Wave: selection changed. Select the expression again'
    endif
    for [l:start,l:end] in getregionpos(getpos("'<"), getpos("'>"), {'type': visualmode()})
      if l:start[2] && l:end[2] >= l:start[2]
        call add(l:rows, printf('%d %d %d', l:start[1], l:start[2], l:end[2]))
      endif
    endfor
  else
    for l:n in range(a:first, a:last)
      call add(l:rows, printf('%d 1 %d', l:n, max([1, strlen(getline(l:n))])))
    endfor
  endif
  return join(l:rows, "\n")
endfunction

function! cavim#wave#plan(group, first, last) abort
  call listener_flush(bufnr('%'))
  let l:ranges = ''
  if empty(a:group)
    let l:ranges = s:ranges(a:first, a:last)
    if empty(l:ranges)
      throw 'Wave: empty selection'
    endif
    if !empty(filter(getline(a:first + 1, a:last), 'v:val =~# "^\\s*module\\>"'))
      throw 'Wave: select an expression within one module'
    endif
  elseif a:group !~# '^' . s:part . '\%(\.' . s:part . '\)*$'
    throw 'Wave: expected group prefix or TOP.instance.group'
  endif
  " Resolve once for the whole selection. Group prefixes use exactly the
  " same instance syntax and project checks as single signal requests.
  let l:t = s:instance(empty(a:group) ? 'selection' : a:group)
  if empty(l:t)
    return {}
  endif
  let l:uri = cavim#lsp#buffer_uri()
  let l:group = empty(a:group) ? '' : l:t.signal
  let l:r = cavim#lsp#execute('lazyverilog.waveSignals', [l:uri, l:t.instance, l:group, l:ranges])
  if !l:r.ok || type(l:r.result) != v:t_dict || !has_key(l:r.result, 'signals')
    throw 'Wave: ' . (l:r.ok && type(l:r.result) == v:t_dict
          \ ? get(l:r.result, 'error', 'invalid signal response') : 'requires D3 server and a unique compilation group')
  endif
  return s:paths(l:t, l:r.result.signals, l:r.result.partial, get(l:r.result, 'leaves', []))
endfunction

function! cavim#wave#fsm_plan(name) abort
  if &modified
    call cavim#lsp#wait_parsed(bufnr('%'))
  endif
  let l:t = s:instance(empty(a:name) ? 'fsm' : a:name)
  if empty(l:t)
    return {}
  endif
  let l:r = cavim#lsp#execute('lazyverilog.waveSignals',
        \ [cavim#lsp#buffer_uri(), l:t.instance, '@fsm', ''])
  if !l:r.ok || type(l:r.result) != v:t_dict || !has_key(l:r.result, 'machines')
    throw 'Wave: ' . (l:r.ok && type(l:r.result) == v:t_dict
          \ ? get(l:r.result, 'error', 'requires D4 server') : 'FSM analysis unavailable')
  endif
  let l:items = l:r.result.machines
  if !empty(a:name)
    let l:path = l:t.instance . '.' . l:t.signal
    call filter(l:items, 'v:val.current ==# l:path || v:val.next ==# l:path')
  endif
  if empty(l:items)
    throw 'Wave: no matching state machine in ' . l:t.instance
          \ . (l:r.result.partial ? '. Check RTL diagnostics' : '')
  endif
  let l:labels = map(copy(l:items), 'v:val.current . (empty(v:val.next) ? "  (one process)" : " <- " . v:val.next)')
  let l:i = len(l:items) == 1 ? 0 : cavim#ui#select(l:labels, 'Add which state machine?')
  if l:i < 0
    return {}
  endif
  return s:paths(l:t, l:items[l:i].signals, l:r.result.partial)
endfunction

function! s:paths(target, signals, partial, ...) abort
  let l:plan = {'target': a:target, 'pairs': [], 'failed': [], 'partial': a:partial}
  let l:seen = {}
  let l:leaves = a:0 ? a:1 : []
  for l:i in range(len(a:signals))
    let l:path = a:signals[l:i]
    try
      let [l:scope, l:name] = s:wave_path(l:path, get(l:leaves, l:i, matchstr(l:path, '[^.]*$')))
    catch /^Wave:/
      call add(l:plan.failed, l:path . '  ' . v:exception)
      continue
    endtry
    let l:key = l:scope . '/' . l:name
    if !has_key(l:seen, l:key)
      let l:seen[l:key] = 1
      call add(l:plan.pairs, [l:scope, l:name])
    endif
  endfor
  return l:plan
endfunction

function! s:report(lines) abort
  let l:buf = cavim#ui#scratch_buffer('CavimWaveReport')
  call cavim#ui#set_lines(l:buf, a:lines)
  if bufwinid(l:buf) < 0
    call cavim#ui#show_in_split(l:buf, 'bottom')
  else
    call win_gotoid(bufwinid(l:buf))
  endif
  setlocal wrap
  nnoremap <silent><buffer> q :close<CR>
  normal! gg
endfunction

function! cavim#wave#batch(group, first, last, ...) abort
  try
    call s:session()
    let l:p = a:0 ? cavim#wave#fsm_plan(a:1)
          \ : cavim#wave#plan(a:group, a:first, a:last)
    if empty(l:p)
      return 0
    endif
    let l:added = []
    let l:db = ''
    if !empty(l:p.pairs)
      " Verdi answers for as many as it did in a few seconds.
      let l:statuses = []
      while len(l:statuses) < len(l:p.pairs)
        let l:from = len(l:statuses)
        let l:words = map(l:p.pairs[l:from : l:from + 499], '"{{" . v:val[0] . "} {" . v:val[1] . "}}"')
        let l:r = s:send('cv_wave_batch {' . join(l:words, ' ') . '}')
        if !l:r.ok
          throw 'Wave: ' . l:r.result . (l:from ? '. ' . l:from . ' signals are done; check the nWave list' : '')
        endif
        let l:split = stridx(l:r.result, "\t")
        let l:got = split(strpart(l:r.result, 0, l:split), ',')
        if l:split < 0 || empty(l:got) || len(l:got) > len(l:words)
          throw 'Wave: incomplete reply. Check the nWave list before retrying'
        endif
        let l:statuses += l:got
        let l:db = strpart(l:r.result, l:split + 1)
        if len(l:statuses) < len(l:p.pairs)
          redraw
          echo printf('CvWave: %d of %d signals (CTRL-C stops)', len(l:statuses), len(l:p.pairs))
        endif
      endwhile
      let l:reasons = {'scope': 'scope missing', 'missing': 'not visible or bit outside range',
            \ 'refused': 'nWave refused signal', 'error': 'Verdi Tcl error'}
      for l:i in range(len(l:statuses))
        let l:path = join(l:p.pairs[l:i], '/')
        if l:statuses[l:i] ==# 'added'
          call add(l:added, l:path)
        else
          call add(l:p.failed, l:path . '  ' . get(l:reasons, l:statuses[l:i], 'unknown response'))
        endif
      endfor
    endif
    if !empty(l:added) && l:p.target.local
      call cavim#instpath#remember(win_getid(), bufnr('%'), cavim#instpath#cursor_module(), l:p.target.instance)
    endif
    let l:summary = printf('CvWave: %d added, %d failed', len(l:added), len(l:p.failed))
    if l:p.partial || !empty(l:p.failed)
      call s:report([l:summary . '   q: close', l:db]
            \ + (l:p.partial ? ['Incomplete elaboration. Check diagnostics for omitted expressions.'] : [])
            \ + (l:p.failed ==# filter(copy(l:p.failed), 'v:val !~# "not visible"') ? []
            \   : ['Not dumped? Structs and arrays need "+struct", "+packedmda" or "+all" (memories too) in $fsdbDumpvars.'])
            \ + l:p.failed + map(l:added, '"Added  " . v:val'))
    elseif empty(l:added)
      throw 'Wave: no signals found for ' . (empty(a:group)
            \ ? 'selection. Is it an inactive generate branch in this instance?' : a:group . '_*')
    else
      call cavim#ui#echo(l:summary . ' in ' . fnamemodify(l:db, ':~:.'), 'None')
    endif
    return len(l:added)
  catch /^Wave:/
    call cavim#ui#warn('Cv' . v:exception)
    return 0
  endtry
endfunction

function! cavim#wave#command(arg, count, first, last) abort
  if !a:count
    return cavim#wave#run(a:arg)
  endif
  if !empty(a:arg)
    call cavim#ui#warn('CvWave: use a selection or a signal name')
    return 0
  endif
  return cavim#wave#batch('', a:first, a:last)
endfunction

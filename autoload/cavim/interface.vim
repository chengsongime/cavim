" :CvInterface <inst1> <inst2>  — connection table between two instances
" :CvInterface <inst>            — all wires of one instance
"
" Port of the Neovim plugin's interface views.  The tables are plain scratch
" buffers (no floating windows in gvim); C / D open command-line prompts for
" connecting or disconnecting rows.

if exists('g:autoloaded_cavim_interface')
  finish
endif
let g:autoloaded_cavim_interface = 1

let s:pair_buf_name = 'CavimInterface'
let s:single_buf_name = 'CavimSingleInterface'

" ---------------------------------------------------------------------------
" Entry points / commands
" ---------------------------------------------------------------------------

function! cavim#interface#command(argstr) abort
  let l:args = filter(split(a:argstr), '!empty(v:val)')
  if empty(l:args)
    let l:args = s:under_cursor()
  endif
  if empty(l:args)
    call cavim#ui#error('Put the cursor on an instance, or :cvinterface INST1 [INST2] (<Tab> completes the names)')
    return
  endif
  if len(l:args) == 1
    call cavim#interface#single(l:args[0])
  else
    call cavim#interface#open(l:args[0], l:args[1])
  endif
endfunction

" [name] of the instance whose text the cursor is in, else [].
function! s:under_cursor() abort
  let [l:buf, l:uri, l:module] = s:origin()
  if l:buf != bufnr('%') || empty(l:module)
    return []
  endif
  let [l:lnum, l:names] = [line('.'), []]
  for l:g in get(cavim#index#groups(l:uri, ['parent:' . l:module]), 'groups', [])
    if l:g.parent_module !=# l:module || l:g.file_uri !=# l:uri || l:lnum > get(l:g, 'end_line', l:g.line)
      continue
    endif
    " line is that of the name: the parameters are above it.
    let l:top = l:g.line
    while l:top > l:lnum && getline(l:top) !~# '\C\<' . escape(l:g.module_name, '$') . '\>' && getline(l:top - 1) !~# ';'
      let l:top -= 1
    endwhile
    if l:top <= l:lnum
      let l:names += map(copy(get(l:g, 'names', [])), 'substitute(v:val, "\\[.*", "", "")')
    endif
  endfor
  call uniq(sort(l:names))
  " Several on one line: the one whose name the cursor is on.
  return len(l:names) == 1 ? l:names : filter(l:names, 'v:val ==# expand("<cword>")')
endfunction

function! cavim#interface#complete(lead, line, pos) abort
  let [l:buf, l:uri, l:module] = s:origin()
  return empty(l:module) ? [] : filter(uniq(sort(cavim#group#child_names(l:uri, l:module))), 'stridx(v:val, a:lead) == 0')
endfunction

" Which source the instances are in: [buffer, uri, module of the cursor], or
" those of the table when the command is given from one.
function! s:origin() abort
  let l:meta = get(b:, 'cavim_interface', {})
  if !empty(l:meta)
    return [l:meta.src_bufnr, l:meta.uri, l:meta.module]
  endif
  return [bufnr('%'), cavim#lsp#buffer_uri(), cavim#instpath#cursor_module()]
endfunction

function! cavim#interface#open(inst1_name, inst2_name) abort
  let [l:src_buf, l:uri, l:module] = s:origin()
  call s:request_pair(l:src_buf, l:uri, a:inst1_name, a:inst2_name, -1, l:module)
endfunction

function! cavim#interface#single(inst_name) abort
  let [l:src_buf, l:uri, l:module] = s:origin()
  call s:request_single(l:src_buf, l:uri, a:inst_name, l:module)
endfunction

" ---------------------------------------------------------------------------
" Shared table rendering
" ---------------------------------------------------------------------------

function! s:show_table(name, lines, highlights) abort
  call cavim#ui#define_highlights()
  let l:bnr = cavim#ui#scratch_buffer(a:name)
  call cavim#ui#set_lines(l:bnr, a:lines)
  let l:win = cavim#ui#window_for_buffer(l:bnr)
  if l:win < 0
    let l:win = cavim#ui#show_in_split(l:bnr, 'bottom')
    let l:height = max([5, min([len(a:lines) + 1, 30])])
    try
      execute 'resize' l:height
    catch
    endtry
  endif
  call win_execute(l:win, 'setlocal nonumber norelativenumber nowrap nolist nospell cursorline')
  call cavim#ui#clear_matches(l:win)
  for l:item in a:highlights
    call cavim#ui#match_line(l:win, l:item[0], l:item[1])
  endfor
  return [l:bnr, l:win]
endfunction

" A net as the two sides write it: `x`, `x = x[0]` for one net written in two
" ways, `bus ~ bus[3:0]` when they have only a part in common.
function! s:net_text(row, other_key) abort
  let l:signal = get(a:row, 'signal', '')
  if !has_key(a:row, a:other_key)
    return l:signal
  endif
  return l:signal . (get(a:row, 'partial', v:false) ? ' ~ ' : ' = ') . a:row[a:other_key]
endfunction

" The line under the table that explains s:net_text(), when a row needs it.
function! s:net_legend(rows, other_key) abort
  let l:two = filter(copy(a:rows), 'has_key(v:val, a:other_key)')
  let l:partial = len(filter(copy(l:two), 'get(v:val, "partial", v:false)'))
  return join((l:partial < len(l:two) ? ['x = y: one net, written in two ways'] : [])
        \ + (l:partial ? ['x ~ y: only a part in common'] : []), '   ')
endfunction

function! s:find_port(ports, name) abort
  for l:p in a:ports
    if get(l:p, 'name', '') ==# a:name
      return l:p
    endif
  endfor
  return {}
endfunction

function! s:row_seps(d1, d2, p1_empty) abort
  " Returns [left_sep, right_sep].  Mirrors the Neovim plugin's arrows.
  if a:p1_empty
    let l:sl = ' | '
  elseif a:d1 ==# 'output'
    let l:sl = ' → '
  elseif a:d1 ==# 'input'
    let l:sl = ' ← '
  elseif a:d1 ==# 'inout'
    let l:sl = ' ↔ '
  else
    let l:sl = ' | '
  endif
  if a:d2 ==# 'input'
    let l:sr = ' → '
  elseif a:d2 ==# 'output'
    let l:sr = ' ← '
  elseif a:d2 ==# 'inout'
    let l:sr = ' ↔ '
  else
    let l:sr = ' | '
  endif
  return [l:sl, l:sr]
endfunction

" ---------------------------------------------------------------------------
" Pair view: :CvInterface <inst1> <inst2>
" ---------------------------------------------------------------------------

" module: the module the instances are written in; a file can have several with
" an instance of that name.
" Optional a:1: the server's answer from just before an edit.  Right after
" C/D the server is re-parsing the buffer: for ~100 ms it answers
" {"error": "instance not found"}, and then may still serve the old index
" snapshot.  Poll until a non-error answer that differs from a:1 arrives
" (give up after ~3 s and show what we have).
function! s:request_pair(src_buf, uri, inst1_name, inst2_name, target_buf, module, ...) abort
  let l:stale = a:0 ? a:1 : v:null
  let l:start = reltime()
  let l:try = 0
  while 1
    let l:res = cavim#lsp#execute('lazyverilog.interface',
          \ [a:uri, a:inst1_name, a:inst2_name, a:module])
    if type(l:stale) == v:t_none || !l:res.ok || reltimefloat(reltime(l:start)) >= 3.0
      break
    endif
    let l:transient = type(l:res.result) == v:t_dict && has_key(l:res.result, 'error')
    if !l:transient && l:res.result != l:stale
      break
    endif
    call cavim#lsp#pause(l:try, 100)
    let l:try += 1
  endwhile
  if !l:res.ok
    call cavim#ui#error('Interface: ' . l:res.error)
    return
  endif
  if type(l:res.result) != v:t_dict || empty(l:res.result)
    call cavim#ui#warn('Interface: no data returned')
    return
  endif
  if has_key(l:res.result, 'error')
    call cavim#ui#error('Interface: ' . l:res.result.error)
    return
  endif
  let l:res.result.module = get(l:res.result, 'module', a:module)
  call s:show_pair(l:res.result, a:src_buf, a:uri, a:inst1_name, a:inst2_name, a:target_buf)
endfunction

function! s:show_pair(data, src_buf, uri, inst1_name, inst2_name, target_buf) abort
  let l:inst1_name = get(get(a:data, 'inst1', {}), 'name', a:inst1_name)
  let l:inst2_name = get(get(a:data, 'inst2', {}), 'name', a:inst2_name)
  " Parameters come as ports with direction "parameter": they are not
  " connections, so they get their own line under the table (REVIEW 32).
  let l:all1 = get(get(a:data, 'inst1', {}), 'ports', [])
  let l:all2 = get(get(a:data, 'inst2', {}), 'ports', [])
  let l:ports1 = filter(copy(l:all1), '!s:is_param(get(v:val, "direction", ""))')
  let l:ports2 = filter(copy(l:all2), '!s:is_param(get(v:val, "direction", ""))')
  let l:params = [[l:inst1_name, s:params(l:all1, 'name', 'type', 'direction')],
        \ [l:inst2_name, s:params(l:all2, 'name', 'type', 'direction')]]
  let l:pnames1 = map(copy(l:params[0][1]), 'v:val[0]')
  let l:pnames2 = map(copy(l:params[1][1]), 'v:val[0]')
  let l:conns = filter(copy(get(a:data, 'connections', [])),
        \ 'index(l:pnames1, get(v:val, "inst1_port", "")) < 0 && index(l:pnames2, get(v:val, "inst2_port", "")) < 0')

  let l:port1_dir = {}
  let l:port2_dir = {}
  let l:port2_map = {}
  for l:p in l:ports1
    let l:port1_dir[l:p.name] = get(l:p, 'direction', '')
  endfor
  for l:p in l:ports2
    let l:port2_dir[l:p.name] = get(l:p, 'direction', '')
    let l:port2_map[l:p.name] = l:p
  endfor

  let l:rows = []
  let l:covered2 = {}
  for l:conn in l:conns
    let l:p1 = s:find_port(l:ports1, get(l:conn, 'inst1_port', ''))
    let l:p2 = get(l:port2_map, get(l:conn, 'inst2_port', ''), {})
    let l:d1 = get(l:port1_dir, get(l:conn, 'inst1_port', ''), '')
    let l:d2 = get(l:port2_dir, get(l:conn, 'inst2_port', ''), '')
    let l:connected = !empty(get(l:conn, 'signal', ''))
    call add(l:rows, {
          \ 'c1t': get(l:p1, 'type', ''),
          \ 'c1n': get(l:p1, 'name', ''),
          \ 'c2t': get(l:conn, 'signal_type', ''),
          \ 'c2n': s:net_text(l:conn, 'signal2'),
          \ 'c3t': get(l:p2, 'type', ''),
          \ 'c3n': get(l:p2, 'name', ''),
          \ 'connected': l:connected,
          \ 'warn_dir': l:connected && !empty(l:d1) && !empty(l:d2) && l:d1 ==# l:d2 && l:d1 !=# 'inout',
          \ 'inst1_port': get(l:conn, 'inst1_port', ''),
          \ 'inst2_port': get(l:conn, 'inst2_port', ''),
          \ 'signal': get(l:conn, 'signal', ''),
          \ 'signal2': get(l:conn, 'signal2', get(l:conn, 'signal', '')),
          \ 'partial': get(l:conn, 'partial', v:false),
          \ 'no_signal1': get(l:p1, 'no_signal', ''),
          \ 'no_signal2': get(l:p2, 'no_signal', ''),
          \ 'sig_type': get(l:conn, 'signal_type', ''),
          \ 'inst1_dir': l:d1,
          \ 'inst2_dir': l:d2,
          \ })
    if !empty(get(l:conn, 'inst2_port', ''))
      let l:covered2[l:conn.inst2_port] = 1
    endif
  endfor
  for l:p in l:ports2
    if !has_key(l:covered2, l:p.name)
      let l:d2 = get(l:port2_dir, l:p.name, '')
      let l:sig = get(l:p, 'signal', '')
      let l:sgt = get(l:p, 'signal_type', '')
      call add(l:rows, {
            \ 'c1t': '', 'c1n': '', 'c2t': l:sgt, 'c2n': l:sig,
            \ 'c3t': get(l:p, 'type', ''), 'c3n': get(l:p, 'name', ''),
            \ 'connected': !empty(l:sig), 'warn_dir': 0,
            \ 'inst1_port': '', 'inst2_port': get(l:p, 'name', ''),
            \ 'signal': l:sig, 'sig_type': l:sgt, 'signal2': l:sig, 'partial': v:false,
            \ 'no_signal1': '', 'no_signal2': get(l:p, 'no_signal', ''),
            \ 'inst1_dir': '', 'inst2_dir': l:d2,
            \ })
    endif
  endfor

  let l:n_rows = len(l:rows)
  let l:w_num = max([2, strlen(string(l:n_rows))])
  let l:w1t = 4
  let l:w1n = 4
  let l:w2t = 4
  let l:w2n = 4
  let l:w3t = 4
  let l:w3n = 4
  for l:r in l:rows
    let l:w1t = max([l:w1t, strlen(l:r.c1t)])
    let l:w1n = max([l:w1n, strlen(l:r.c1n)])
    let l:w2t = max([l:w2t, strlen(l:r.c2t)])
    let l:w2n = max([l:w2n, strlen(l:r.c2n)])
    let l:w3t = max([l:w3t, strlen(l:r.c3t)])
    let l:w3n = max([l:w3n, strlen(l:r.c3n)])
  endfor
  " The module both are in, over the nets.
  let l:where = 'in ' . a:data.module
  if strlen(l:where) > l:w2t + 1 + l:w2n
    let l:w2n = strlen(l:where) - l:w2t - 1
  endif
  let l:col1_w = l:w1t + 1 + l:w1n
  let l:col2_w = l:w2t + 1 + l:w2n
  let l:col3_w = l:w3t + 1 + l:w3n
  if strlen(l:inst1_name) > l:col1_w
    let l:w1n += strlen(l:inst1_name) - l:col1_w
    let l:col1_w = strlen(l:inst1_name)
  endif
  if strlen(l:inst2_name) > l:col3_w
    let l:w3n += strlen(l:inst2_name) - l:col3_w
    let l:col3_w = strlen(l:inst2_name)
  endif

  let l:num_blank = repeat(' ', l:w_num) . '  '
  let l:sub1 = printf('%-' . l:w1t . 's', 'type') . ' ' . printf('%-' . l:w1n . 's', 'name')
  let l:sub2 = printf('%-' . l:w2t . 's', 'type') . ' ' . printf('%-' . l:w2n . 's', 'name')
  let l:sub3 = printf('%-' . l:w3t . 's', 'type') . ' ' . printf('%-' . l:w3n . 's', 'name')
  let l:header = l:num_blank . '| '
        \ . printf('%-' . l:col1_w . 's', l:inst1_name) . ' | '
        \ . printf('%-' . l:col2_w . 's', l:where) . ' | '
        \ . printf('%-' . l:col3_w . 's', l:inst2_name) . ' |'
  let l:subhdr = l:num_blank . '| ' . l:sub1 . ' | ' . l:sub2 . ' | ' . l:sub3 . ' |'
  let l:sep_len = l:w_num + 4 + l:col1_w + 3 + l:col2_w + 3 + l:col3_w + 2
  let l:sep_line = repeat('─', l:sep_len)

  let l:lines = [l:header, l:subhdr, l:sep_line]
  let l:dim_lnums = []
  let l:warn_lnums = []
  let l:row_data = []
  let l:i = 0
  for l:r in l:rows
    let l:i += 1
    let l:lnum = len(l:lines) + 1
    if !l:r.connected
      call add(l:dim_lnums, l:lnum)
    elseif l:r.warn_dir
      call add(l:warn_lnums, l:lnum)
    endif
    let [l:sl, l:sr] = s:row_seps(l:r.inst1_dir, l:r.inst2_dir, empty(l:r.inst1_port))
    let l:num_str = printf('%' . l:w_num . 'd', l:i) . '  | '
    let l:c1 = printf('%-' . l:w1t . 's', l:r.c1t) . ' ' . printf('%-' . l:w1n . 's', l:r.c1n)
    let l:c2 = printf('%-' . l:w2t . 's', l:r.c2t) . ' ' . printf('%-' . l:w2n . 's', l:r.c2n)
    let l:c3 = printf('%-' . l:w3t . 's', l:r.c3t) . ' ' . printf('%-' . l:w3n . 's', l:r.c3n)
    call add(l:lines, l:num_str . l:c1 . l:sl . l:c2 . l:sr . l:c3 . ' |')
    call add(l:row_data, {
          \ 'inst1_port': l:r.inst1_port,
          \ 'inst2_port': l:r.inst2_port,
          \ 'signal': l:r.signal,
          \ 'signal2': l:r.signal2,
          \ 'partial': l:r.partial,
          \ 'no_signal1': l:r.no_signal1,
          \ 'no_signal2': l:r.no_signal2,
          \ 'sig_type': l:r.sig_type,
          \ 'inst1_type': l:r.c1t,
          \ 'inst2_type': l:r.c3t,
          \ 'inst1_dir': l:r.inst1_dir,
          \ 'inst2_dir': l:r.inst2_dir,
          \ })
  endfor
  call add(l:lines, l:sep_line)
  let l:param_lnums = s:add_param_lines(l:lines, l:num_blank, l:params)
  let l:legend = s:net_legend(l:conns, 'signal2')
  if !empty(l:legend)
    call add(l:lines, l:num_blank . '  ' . l:legend)
    call add(l:param_lnums, len(l:lines))
  endif
  call add(l:lines, l:num_blank . '  C: connect (on the two rows)  D: disconnect this row  gC: group  q:quit')

  let l:hl = [[1, 'CavimInterfaceTitle'], [2, 'CavimInterfaceSub'],
        \ [3, 'CavimInterfaceDim']]
  for l:lnum in l:dim_lnums
    call add(l:hl, [l:lnum, 'CavimInterfaceDim'])
  endfor
  for l:lnum in l:warn_lnums
    call add(l:hl, [l:lnum, 'CavimInterfaceWarn'])
  endfor
  call add(l:hl, [len(l:lines) - 1 - len(l:param_lnums), 'CavimInterfaceDim'])
  for l:lnum in l:param_lnums
    call add(l:hl, [l:lnum, 'CavimInterfaceSub'])
  endfor
  call add(l:hl, [len(l:lines), 'CavimInterfaceDim'])

  let l:buf_name = a:target_buf >= 0 ? bufname(a:target_buf) : s:pair_buf_name
  let l:window_focus = win_getid()
  let [l:bnr, l:win] = s:show_table(l:buf_name, l:lines, l:hl)
  call setbufvar(l:bnr, 'cavim_interface', {
        \ 'src_bufnr': a:src_buf,
        \ 'uri': a:uri,
        \ 'module': a:data.module,
        \ 'inst1_name': l:inst1_name,
        \ 'inst2_name': l:inst2_name,
        \ 'group_ports': [copy(l:ports1), copy(l:ports2)],
        \ 'row_data': l:row_data,
        \ })
  call win_execute(l:win, 'nnoremap <buffer> <silent> q :call cavim#interface#close()<CR>')
  call win_execute(l:win, 'nnoremap <buffer> <silent> C :call cavim#interface#connect_from_view()<CR>')
  call win_execute(l:win, 'nnoremap <buffer> <silent> D :call cavim#interface#disconnect_from_view()<CR>')
  call win_execute(l:win, 'nnoremap <buffer> <silent> gC :call cavim#interface#group_from_view()<CR>')
  call win_execute(l:win, 'nnoremap <buffer> <silent> <Esc> :call cavim#interface#cancel_pending()<CR>')
  call s:clear_pending(l:bnr)
  " Keep focus on the interface window (mirrors the Neovim floating window).
  call win_gotoid(l:win)
endfunction

function! cavim#interface#group_from_view() abort
  let l:table = bufnr('%')
  let l:m = b:cavim_interface
  let l:src = cavim#ui#window_for_buffer(l:m.src_bufnr)
  if l:src < 0
    call cavim#ui#warn('ConnectGroup: reopen the source window first')
    return
  endif
  let l:args = []
  for l:side in ['inst1', 'inst2']
    let l:groups = {}
    let l:ports = l:m.group_ports[len(l:args)]
    " i_ and o_ as directions, not as names (E203's i_icb/o_icb are the
    " upstream and the downstream bus).
    let l:marked = filter(copy(l:ports), 'v:val.name =~? "^[io]_."')
    let l:i_o = !empty(l:marked) && empty(filter(copy(l:marked),
          \ '(v:val.name =~? "^o_") != (get(v:val, "direction", "") ==? "output")'))
    for l:name in map(copy(l:ports), 'v:val.name')
      " cfg_awvalid_i is the field awvalid of cfg, i_wb_cyc the field cyc of
      " wb: the direction mark is not a level of the group name.
      let l:name = substitute(l:name, '\c_\%(i\|o\|in\|out\)$', '', '')
      if l:i_o
        let l:name = substitute(l:name, '\c^[io]_\ze.', '', '')
      endif
      let l:i = stridx(l:name, '_')
      while l:i >= 0
        if l:i && l:i+1 < strlen(l:name)
          let l:key = strpart(l:name, 0, l:i)
          let l:groups[l:key] = get(l:groups, l:key, 0) + 1
        endif
        let l:i = stridx(l:name, '_', l:i+1)
      endwhile
    endfor
    " One signal is not a group: a 60-port instance listed 160 of them.
    if max(values(l:groups)) > 1
      call filter(l:groups, 'v:val > 1')
    endif
    let l:choices = sort(keys(l:groups))
    let l:inst = l:m[l:side . '_name']
    let l:pick = cavim#ui#select(l:choices, 'Group on ' . l:inst)
    if l:pick < 0
      return
    endif
    call add(l:args, l:inst . '.' . l:choices[l:pick])
  endfor
  let l:prefix = cavim#ui#input('Wire prefix: ')
  if empty(l:prefix) || l:prefix =~# '\s'
    return
  endif
  call s:clear_pending(l:table)
  let l:win = win_getid()
  let l:before = s:pair_data(l:m)
  if win_gotoid(l:src) && cavim#group#command(join(l:args + [l:prefix], ' '))
    call s:request_pair(l:m.src_bufnr, l:m.uri, l:m.inst1_name, l:m.inst2_name, l:table, l:m.module, l:before)
  endif
  call win_gotoid(l:win)
endfunction

function! cavim#interface#cancel_pending() abort
  if !empty(get(b:, 'cavim_interface_pending', {}))
    call s:clear_pending(bufnr('%'))
    call cavim#ui#echo('Connect cancelled', 'None')
  endif
endfunction

function! cavim#interface#close() abort
  let l:bnr = bufnr('%')
  if bufname(l:bnr) ==# s:pair_buf_name || bufname(l:bnr) ==# s:single_buf_name
    close!
  endif
endfunction

" ---------------------------------------------------------------------------
" Connect / disconnect flows on the pair view
" ---------------------------------------------------------------------------

" Raw server answer for the pair in meta (v:null on failure); used as the
" before-edit baseline for s:request_pair().
function! s:pair_data(meta) abort
  let l:res = cavim#lsp#execute('lazyverilog.interface',
        \ [a:meta.uri, a:meta.inst1_name, a:meta.inst2_name, a:meta.module])
  return l:res.ok ? l:res.result : v:null
endfunction

" Table row (1-based) under the cursor, or 0 off the rows.  Rows start
" after the two header lines and the rule.
function! s:cursor_row(meta) abort
  let l:r = line('.') - 3
  return l:r >= 1 && l:r <= len(get(a:meta, 'row_data', [])) ? l:r : 0
endfunction

function! s:clear_pending(bnr) abort
  let l:p = getbufvar(a:bnr, 'cavim_interface_pending', {})
  if !empty(l:p)
    silent! call matchdelete(l:p.match, l:p.win)
    call setbufvar(a:bnr, 'cavim_interface_pending', {})
  endif
endfunction

" C on the pair table (REVIEW 33): on a row, the first press picks that
" row's inst1 port, the second (on any row) its inst2 port, then only the
" wire name is asked, with the driving port's name offered.  Off the rows,
" it asks for the two row numbers as before.
function! cavim#interface#connect_from_view() abort
  let l:bnr = bufnr('%')
  let l:meta = getbufvar(l:bnr, 'cavim_interface', {})
  if empty(l:meta) || !has_key(l:meta, 'row_data')
    return
  endif
  let l:r = s:cursor_row(l:meta)
  let l:pending = getbufvar(l:bnr, 'cavim_interface_pending', {})
  if l:r > 0 && empty(l:pending)
    let l:rd = l:meta.row_data[l:r - 1]
    if empty(l:rd.inst1_port)
      call cavim#ui#error('Connect: row ' . l:r . ' has no ' . l:meta.inst1_name . ' port')
      return
    endif
    if s:refuse_no_signal(l:meta.inst1_name . '.' . l:rd.inst1_port, l:rd.no_signal1)
      return
    endif
    call setbufvar(l:bnr, 'cavim_interface_pending', {'row': l:r, 'win': win_getid(),
          \ 'match': matchaddpos('CavimInterfacePick', [line('.')], 20)})
    call cavim#ui#echo('Connect: ' . l:meta.inst1_name . '.' . l:rd.inst1_port
          \ . ' picked; press C on the ' . l:meta.inst2_name . ' port''s row (Esc cancels)', 'None')
    return
  elseif l:r > 0
    call s:clear_pending(l:bnr)
    let l:r1 = l:pending.row
    let l:rd1 = l:meta.row_data[l:r1 - 1]
    let l:rd2 = l:meta.row_data[l:r - 1]
    if empty(l:rd2.inst2_port)
      call cavim#ui#error('Connect: row ' . l:r . ' has no ' . l:meta.inst2_name . ' port')
      return
    endif
    if s:refuse_no_signal(l:meta.inst2_name . '.' . l:rd2.inst2_port, l:rd2.no_signal2)
      return
    endif
    if l:rd2.inst2_dir ==# 'output' && l:rd1.inst1_dir !=# 'output'
      let l:suggest = cavim#connect#wire_name(l:meta.inst2_name, l:rd2.inst2_port,
            \ l:meta.inst1_name, l:rd1.inst1_port)
      let l:held = l:rd2.signal2
    else
      let l:suggest = cavim#connect#wire_name(l:meta.inst1_name, l:rd1.inst1_port,
            \ l:meta.inst2_name, l:rd2.inst2_port)
      let l:held = l:rd1.signal
    endif
    if l:held =~# '^\h\w*$'
      let l:suggest = l:held
    endif
    let l:wire = s:ask_wire(l:meta, 'Wire name (' . l:meta.inst1_name . '.' . l:rd1.inst1_port
          \ . ' - ' . l:meta.inst2_name . '.' . l:rd2.inst2_port . '): ', l:suggest)
    if empty(l:wire)
      call cavim#ui#echo('Connect cancelled', 'None')
      return
    endif
    call cavim#interface#connect_row(l:bnr, l:r1, l:r, l:wire)
    return
  endif
  let l:n = len(l:meta.row_data)
  let l:s1 = cavim#ui#input('Connect — inst1 row # (1-' . l:n . '): ')
  if empty(l:s1)
    return
  endif
  let l:r1 = str2nr(l:s1)
  if l:r1 < 1 || l:r1 > l:n
    call cavim#ui#error('invalid row: ' . l:s1)
    return
  endif
  let l:s2 = cavim#ui#input('Connect — inst2 row # (1-' . l:n . '): ')
  if empty(l:s2)
    return
  endif
  let l:r2 = str2nr(l:s2)
  if l:r2 < 1 || l:r2 > l:n
    call cavim#ui#error('invalid row: ' . l:s2)
    return
  endif
  let l:wire = s:ask_wire(l:meta, 'Wire name: ', '')
  if empty(l:wire)
    return
  endif
  call cavim#interface#connect_row(l:bnr, l:r1, l:r2, l:wire)
endfunction

" A wire name for the table's module, asked until it can be one.
function! s:ask_wire(meta, prompt, default) abort
  while 1
    let l:name = cavim#ui#input(a:prompt, a:default)
    let l:problem = empty(l:name) ? '' : cavim#connect#name_problem(a:meta.uri, a:meta.module, l:name, '')
    if empty(l:problem)
      return l:name
    endif
    call cavim#ui#error('Connect: ' . l:problem)
  endwhile
endfunction

" C connects signals; `what`: "an interface port (bus_if.slave)", or empty.
function! s:refuse_no_signal(port, what) abort
  if empty(a:what)
    return 0
  endif
  call cavim#ui#error('Connect: ' . a:port . ' is ' . a:what
        \ . '; C connects signals, write an interface connection in the source')
  return 1
endfunction

" Programmatic connect (used by the flow and by tests).
function! cavim#interface#connect_row(bnr, r1, r2, wire_name) abort
  let l:meta = getbufvar(a:bnr, 'cavim_interface', {})
  let l:rows = get(l:meta, 'row_data', [])
  if a:r1 < 1 || a:r1 > len(l:rows) || a:r2 < 1 || a:r2 > len(l:rows)
    call cavim#ui#error('invalid row')
    return 0
  endif
  let l:rd1 = l:rows[a:r1 - 1]
  let l:rd2 = l:rows[a:r2 - 1]
  if empty(l:rd1.inst1_port)
    call cavim#ui#error('row ' . a:r1 . ' has no inst1 port')
    return 0
  endif
  if empty(l:rd2.inst2_port)
    call cavim#ui#error('row ' . a:r2 . ' has no inst2 port')
    return 0
  endif
  let l:d1 = l:rd1.inst1_dir
  let l:d2 = l:rd2.inst2_dir
  if s:refuse_no_signal(l:meta.inst1_name . '.' . l:rd1.inst1_port, l:rd1.no_signal1)
        \ || s:refuse_no_signal(l:meta.inst2_name . '.' . l:rd2.inst2_port, l:rd2.no_signal2)
    return 0
  endif
  if !empty(l:d1) && !empty(l:d2) && l:d1 ==# l:d2 && l:d1 !=# 'inout'
    call cavim#ui#error("Cannot connect: both ports are '" . l:d1 . "'")
    return 0
  endif
  if l:rd1.inst1_dir ==# 'output' && !empty(l:rd1.inst1_type)
    let l:wire_type = l:rd1.inst1_type
  elseif l:rd2.inst2_dir ==# 'output' && !empty(l:rd2.inst2_type)
    let l:wire_type = l:rd2.inst2_type
  elseif !empty(l:rd1.inst1_type)
    let l:wire_type = l:rd1.inst1_type
  elseif !empty(l:rd2.inst2_type)
    let l:wire_type = l:rd2.inst2_type
  else
    let l:wire_type = 'logic'
  endif
  let l:before = s:pair_data(l:meta)
  let l:res = cavim#lsp#execute('lazyverilog.interfaceConnect',
        \ [l:meta.uri, l:meta.inst1_name, l:meta.inst2_name,
        \  l:rd1.inst1_port, l:rd2.inst2_port, a:wire_name, l:wire_type, l:meta.module])
  if !l:res.ok
    call cavim#ui#error('Connect: ' . l:res.error)
    return 0
  endif
  if type(l:res.result) == v:t_dict && has_key(l:res.result, 'error')
    call cavim#ui#error('Connect: ' . l:res.result.error)
    return 0
  endif
  let l:result = type(l:res.result) == v:t_dict ? l:res.result : {}
  let l:doubts = get(l:result, 'confirm', [])
  if !empty(l:doubts) && !cavim#ui#confirm(join(l:doubts, "\n") . "\nContinue?", "&Continue\n&Cancel", 2)
    call cavim#ui#echo('Connect cancelled, nothing changed', 'None')
    return 0
  endif
  " An input that carries another signal is replaced only on a yes, old and
  " new shown; the default keeps it (review item 39).
  let l:overrides = get(l:result, 'overrides', [])
  if !empty(l:overrides)
    let l:msg = 'Connect would replace ' . len(l:overrides) . ' existing connection(s):'
    for l:o in l:overrides
      let l:msg .= printf("\n  %s.%s: %s -> %s", get(l:o, 'path', ''), get(l:o, 'port', ''),
            \ get(l:o, 'old', ''), get(l:o, 'new', ''))
    endfor
    if !cavim#ui#confirm(l:msg . "\nReplace them?", "&Replace\n&Cancel", 2)
      call cavim#ui#echo('Connect cancelled: existing connections kept, nothing changed', 'None')
      return 0
    endif
  endif
  " A driven output keeps its signal; the other port reads it.
  for l:k in get(l:result, 'kept', [])
    call cavim#ui#echo('Connect: keeps ' . l:k . '; the other port reads '
          \ . get(l:result, 'signal', ''), 'None')
  endfor
  if !has_key(l:result, 'changes') && !has_key(l:result, 'documentChanges')
    call cavim#ui#echo('Connect: the two ports are connected already, nothing changed', 'None')
    return 1
  endif
  " An end inside `ifdef: the other one is driven with that macro only.
  for l:note in get(l:result, 'notes', [])
    call cavim#ui#echo('Connect: ' . l:note, 'WarningMsg')
  endfor
  call cavim#lsp#apply_workspace_edit(l:result)
  call s:request_pair(l:meta.src_bufnr, l:meta.uri, l:meta.inst1_name,
        \ l:meta.inst2_name, a:bnr, l:meta.module, l:before)
  return 1
endfunction

" D on the pair table: disconnects the row under the cursor (REVIEW 33);
" off the rows it asks for the row number.
function! cavim#interface#disconnect_from_view() abort
  let l:bnr = bufnr('%')
  let l:meta = getbufvar(l:bnr, 'cavim_interface', {})
  if empty(l:meta) || !has_key(l:meta, 'row_data')
    return
  endif
  call s:clear_pending(l:bnr)
  if s:cursor_row(l:meta) > 0
    call cavim#interface#disconnect_row(l:bnr, s:cursor_row(l:meta))
    return
  endif
  let l:n = len(l:meta.row_data)
  let l:s = cavim#ui#input('Disconnect — row # (1-' . l:n . '): ')
  if empty(l:s)
    return
  endif
  let l:r = str2nr(l:s)
  if l:r < 1 || l:r > l:n
    call cavim#ui#error('invalid row: ' . l:s)
    return
  endif
  call cavim#interface#disconnect_row(l:bnr, l:r)
endfunction

function! cavim#interface#disconnect_row(bnr, r) abort
  let l:meta = getbufvar(a:bnr, 'cavim_interface', {})
  let l:rows = get(l:meta, 'row_data', [])
  if a:r < 1 || a:r > len(l:rows)
    call cavim#ui#error('invalid row')
    return 0
  endif
  let l:rd = l:rows[a:r - 1]
  if empty(l:rd.signal)
    call cavim#ui#warn('row ' . a:r . ' has no connection')
    return 0
  endif
  let [l:port1, l:port2, l:signal] = [l:rd.inst1_port, l:rd.inst2_port, l:rd.signal]
  if l:rd.partial
    " The one that has more bits can have other partners: one side only.
    let l:pick = cavim#ui#select([
          \ l:meta.inst1_name . '.' . l:port1 . '  (' . l:rd.signal . ')',
          \ l:meta.inst2_name . '.' . l:port2 . '  (' . l:rd.signal2 . ')'],
          \ 'Only a part in common; disconnect')
    if l:pick < 0
      call cavim#ui#echo('Disconnect cancelled, nothing changed', 'None')
      return 0
    elseif l:pick == 0
      let l:port2 = ''
    else
      let [l:port1, l:signal] = ['', l:rd.signal2]
    endif
  endif
  let l:before = s:pair_data(l:meta)
  let l:res = cavim#lsp#execute('lazyverilog.interfaceDisconnect',
        \ [l:meta.uri, l:meta.inst1_name, l:meta.inst2_name,
        \  l:port1, l:port2, l:signal, l:meta.module])
  if !l:res.ok
    call cavim#ui#error('Disconnect: ' . l:res.error)
    return 0
  endif
  if type(l:res.result) == v:t_dict && has_key(l:res.result, 'error')
    call cavim#ui#error('Disconnect: ' . l:res.result.error)
    return 0
  endif
  let l:result = type(l:res.result) == v:t_dict ? l:res.result : {}
  " What else uses the signal: shown before anything is disconnected; the
  " declaration then stays (review item A1).
  let l:remaining = get(l:result, 'remaining', [])
  if !empty(l:remaining)
    let l:msg = l:signal . ' is still used after this disconnect:'
          \ . "\n  " . join(l:remaining[: 7], "\n  ") . (len(l:remaining) > 8 ? "\n  ..." : '')
          \ . "\nDisconnect the " . (l:rd.partial ? 'port' : 'two ports') . ' (the declaration stays)?'
    if !cavim#ui#confirm(l:msg, "&Disconnect\n&Cancel", 2)
      call cavim#ui#echo('Disconnect cancelled, nothing changed', 'None')
      return 0
    endif
  endif
  if has_key(l:result, 'changes') || has_key(l:result, 'documentChanges')
    call cavim#lsp#apply_workspace_edit(l:result)
  endif
  call s:request_pair(l:meta.src_bufnr, l:meta.uri, l:meta.inst1_name,
        \ l:meta.inst2_name, a:bnr, l:meta.module, l:before)
  return 1
endfunction

" ---------------------------------------------------------------------------
" Single-instance view: :CvInterface <inst>
" ---------------------------------------------------------------------------

function! s:request_single(src_buf, uri, inst_name, module) abort
  let l:res = cavim#lsp#execute('lazyverilog.singleInterface', [a:uri, a:inst_name, a:module])
  if !l:res.ok
    call cavim#ui#error('Interface: ' . l:res.error)
    return
  endif
  if type(l:res.result) != v:t_dict || empty(l:res.result)
    call cavim#ui#warn('Interface: no data returned')
    return
  endif
  if has_key(l:res.result, 'error')
    call cavim#ui#error('Interface: ' . l:res.result.error)
    return
  endif
  let l:res.result.module = get(l:res.result, 'module', a:module)
  call s:show_single(l:res.result, a:src_buf, a:uri, a:inst_name)
endfunction

function! s:show_single(data, src_buf, uri, inst_name) abort
  let l:inst_name = get(get(a:data, 'inst', {}), 'name', a:inst_name)
  let l:all = get(a:data, 'rows', [])
  let l:params = [[l:inst_name, s:params(l:all, 'port_name', 'port_type', 'port_dir')]]
  let l:rows_data = filter(copy(l:all), '!s:is_param(get(v:val, "port_dir", ""))')
  let l:rows = []
  for l:r in l:rows_data
    call add(l:rows, {
          \ 'c1t': get(l:r, 'port_type', ''),
          \ 'c1n': get(l:r, 'port_name', ''),
          \ 'c2t': get(l:r, 'signal_type', ''),
          \ 'c2n': s:net_text(l:r, 'other_signal'),
          \ 'c3t': get(l:r, 'other_inst', ''),
          \ 'c3m': get(l:r, 'other_type', ''),
          \ 'c3n': get(l:r, 'other_port', ''),
          \ 'port_dir': get(l:r, 'port_dir', ''),
          \ 'other_dir': get(l:r, 'other_dir', ''),
          \ })
  endfor
  let l:n_rows = len(l:rows)
  let l:w_num = max([2, strlen(string(l:n_rows))])
  let l:w1t = 1
  let l:w1n = 1
  let l:w2t = 1
  let l:w2n = 1
  let l:w3t = 1
  let l:w3m = 1
  let l:w3n = 1
  for l:r in l:rows
    let l:w1t = max([l:w1t, strlen(l:r.c1t)])
    let l:w1n = max([l:w1n, strlen(l:r.c1n)])
    let l:w2t = max([l:w2t, strlen(l:r.c2t)])
    let l:w2n = max([l:w2n, strlen(l:r.c2n)])
    let l:w3t = max([l:w3t, strlen(l:r.c3t)])
    let l:w3m = max([l:w3m, strlen(l:r.c3m)])
    let l:w3n = max([l:w3n, strlen(l:r.c3n)])
  endfor
  let l:w3t = max([l:w3t, 4])
  let l:w3m = max([l:w3m, 4])
  let l:w3n = max([l:w3n, 4])
  let l:col1_w = l:w1t + 1 + l:w1n
  let l:col2_w = l:w2t + 1 + l:w2n
  let l:col3_w = l:w3t + 1 + l:w3m + 1 + l:w3n
  let l:hdr1 = l:inst_name
  let l:hdr2 = 'wire'
  let l:hdr3 = 'connections in ' . a:data.module
  if strlen(l:hdr1) > l:col1_w
    let l:w1n += strlen(l:hdr1) - l:col1_w
    let l:col1_w = strlen(l:hdr1)
  endif
  if strlen(l:hdr2) > l:col2_w
    let l:w2n += strlen(l:hdr2) - l:col2_w
    let l:col2_w = strlen(l:hdr2)
  endif
  if strlen(l:hdr3) > l:col3_w
    let l:w3n += strlen(l:hdr3) - l:col3_w
    let l:col3_w = strlen(l:hdr3)
  endif

  let l:num_pad = repeat(' ', l:w_num + 2)
  let l:sub_hdr1 = printf('%-' . l:w1t . 's', 'type') . ' ' . printf('%-' . l:w1n . 's', 'name')
  let l:sub_hdr2 = printf('%-' . l:w2t . 's', 'type') . ' ' . printf('%-' . l:w2n . 's', 'name')
  let l:sub_hdr3 = printf('%-' . l:w3t . 's', 'inst') . ' '
        \ . printf('%-' . l:w3m . 's', 'type') . ' '
        \ . printf('%-' . l:w3n . 's', 'port')
  let l:sep_len = l:w_num + 2 + 2 + l:col1_w + 3 + l:col2_w + 3 + l:col3_w + 2
  let l:sep_line = repeat('─', l:sep_len)

  let l:lines = []
  call add(l:lines, l:num_pad . '| ' . printf('%-' . l:col1_w . 's', l:hdr1)
        \ . ' | ' . printf('%-' . l:col2_w . 's', l:hdr2)
        \ . ' | ' . printf('%-' . l:col3_w . 's', l:hdr3) . ' |')
  call add(l:lines, l:num_pad . '| ' . l:sub_hdr1 . ' | ' . l:sub_hdr2
        \ . ' | ' . l:sub_hdr3 . ' |')
  call add(l:lines, l:sep_line)
  let l:dim_lnums = []
  let l:i = 0
  for l:r in l:rows
    let l:i += 1
    let l:lnum = len(l:lines) + 1
    let l:s12 = s:sep12(l:r.port_dir, empty(l:r.c2n))
    let l:s23 = s:sep23(l:r.other_dir, empty(l:r.c3n))
    if empty(l:r.c2n)
      call add(l:dim_lnums, l:lnum)
    endif
    let l:f1 = printf('%-' . l:w1t . 's', l:r.c1t) . ' ' . printf('%-' . l:w1n . 's', l:r.c1n)
    let l:f2 = printf('%-' . l:w2t . 's', l:r.c2t) . ' ' . printf('%-' . l:w2n . 's', l:r.c2n)
    let l:f3 = printf('%-' . l:w3t . 's', l:r.c3t) . ' '
          \ . printf('%-' . l:w3m . 's', l:r.c3m) . ' '
          \ . printf('%-' . l:w3n . 's', l:r.c3n)
    call add(l:lines, printf('%' . l:w_num . 'd', l:i) . '  | ' . l:f1 . l:s12
          \ . l:f2 . l:s23 . l:f3 . ' |')
  endfor
  call add(l:lines, l:sep_line)
  let l:param_lnums = s:add_param_lines(l:lines, l:num_pad, l:params)
  let l:legend = s:net_legend(l:rows_data, 'other_signal')
  if !empty(l:legend)
    call add(l:lines, l:num_pad . '  ' . l:legend)
    call add(l:param_lnums, len(l:lines))
  endif
  call add(l:lines, ' q:quit')

  let l:hl = [[1, 'CavimInterfaceTitle'], [2, 'CavimInterfaceSub'],
        \ [3, 'CavimInterfaceDim']]
  for l:lnum in l:dim_lnums
    call add(l:hl, [l:lnum, 'CavimInterfaceDim'])
  endfor
  call add(l:hl, [len(l:lines) - 1 - len(l:param_lnums), 'CavimInterfaceDim'])
  for l:lnum in l:param_lnums
    call add(l:hl, [l:lnum, 'CavimInterfaceSub'])
  endfor
  call add(l:hl, [len(l:lines), 'CavimInterfaceDim'])

  let [l:bnr, l:win] = s:show_table(s:single_buf_name, l:lines, l:hl)
  call setbufvar(l:bnr, 'cavim_interface', {
        \ 'src_bufnr': a:src_buf,
        \ 'uri': a:uri,
        \ 'module': a:data.module,
        \ 'inst_name': l:inst_name,
        \ })
  call win_execute(l:win, 'nnoremap <buffer> <silent> q :call cavim#interface#close()<CR>')
  call win_gotoid(l:win)
endfunction

" A localparam in the parameter list is no connection either, and an instance
" cannot set it: it is not listed at all.
function! s:is_param(dir) abort
  return a:dir ==# 'parameter' || a:dir ==# 'localparam'
endfunction

" [[name, type], ...] of the parameter entries in items.
function! s:params(items, name_key, type_key, dir_key) abort
  return map(filter(copy(a:items), 'get(v:val, a:dir_key, "") ==# "parameter"'),
        \ '[get(v:val, a:name_key, ""), get(v:val, a:type_key, "")]')
endfunction

" One "parameters" line per instance that has any, e.g.
" "    parameters  u_dst: W_DIV (int), DEPTH (int)".  Returns their lnums.
function! s:add_param_lines(lines, pad, groups) abort
  let l:lnums = []
  for [l:inst, l:ps] in a:groups
    if empty(l:ps)
      continue
    endif
    call add(a:lines, a:pad . '  parameters  ' . l:inst . ': '
          \ . join(map(copy(l:ps), 'v:val[0] . (v:val[1] ==# "" ? "" : " (" . v:val[1] . ")")'), ', '))
    call add(l:lnums, len(a:lines))
  endfor
  return l:lnums
endfunction

function! s:sep12(port_dir, no_sig) abort
  if a:no_sig
    return ' | '
  endif
  if a:port_dir ==# 'output'
    return ' → '
  elseif a:port_dir ==# 'input'
    return ' ← '
  elseif a:port_dir ==# 'inout'
    return ' ↔ '
  endif
  return ' | '
endfunction

function! s:sep23(other_dir, no_other) abort
  if a:no_other
    return ' | '
  endif
  if a:other_dir ==# 'input'
    return ' → '
  elseif a:other_dir ==# 'output'
    return ' ← '
  elseif a:other_dir ==# 'inout'
    return ' ↔ '
  endif
  return ' | '
endfunction

" The testbench template with the ports of its DUT: parameters, signals, a
" clock and a reset for each clock domain, the instance and the start values of
" the inputs.  A template that has no `${CV_DUT} U_DUT (` block, or a DUT the
" project does not have, leaves the template as it is.

" The clocks and resets among the one-bit inputs of a:ports (of cavim#width): a part of
" the name has clk, clock, rst or reset in it (sysclk, aresetn, clkwr, resetSync).  Not
" first, burst, rstrb, rstart, and not what controls one (clken, rst_sel, clkpol) or
" says how it is (clkok, clk_stable, resetok).
" a:1: with the clocks of JTAG and SPI, which a testbench drives bit by bit.
let s:no_control = '\%([^_]*_\=\%(en\|ena\|enable\|dis\|disable\|sel\|select\|mux\|gate\|gating\|pol\|polarity\|cnt\|count\|req\|ack\|valid\|vld\|val'
      \ . '\|ready\|rdy\|start\|stop\|done\|busy\|bypass\|mode\|cfg\|ctl\|ctrl\|lock\|locked\)[bn]\=\d*\%(_\|$\)\)\@!'
let s:status = '\%(ok\|good\|stable\|stb\|fail\|failed\|err\|error\|active\|detect\|detected\|loss\|off\)\d*\%(_\=i\|_in\)\=$'
let s:clock = '\%(^\|_\)\%([^_]*\%(clk\|clock\)' . s:no_control . '\%([^_]*_\=' . s:status . '\)\@![^_]*\|ck\)\%(_\|$\)'
let s:serial = '\%(^\|_\)[ts]ck\%(_\|$\)'
let s:reset = '\%(^\|_\)[^_]*\%(\%(fi\|bu\|wo\)\@<!rst\%(art\|at\|age\|all\|op\|ore\|ep\|rb\|robe\|ream\|ri[dn]\)\@!\|reset\)'
      \ . s:no_control . '\%([^_]*' . s:status . '\)\@![^_]*\%(_\|$\)'
function! cavim#tb#clocks(ports, ...) abort
  let l:in = map(filter(copy(a:ports), 'v:val.direction ==# "input" && v:val.bits == 1'), 'v:val.name')
  " (The words behind a clock that make it a control do so behind a reset.)
  call filter(l:in, '!cavim#protocol#clock_control(substitute(v:val, "\\c\\%(rst\\|reset\\)n\\=", "clk", "g"))')
  let l:resets = filter(copy(l:in), 'v:val =~? s:reset')
  let l:serial = a:0 && a:1
  return {'resets': l:resets, 'clocks': filter(copy(l:in), 'index(l:resets, v:val) < 0'
        \ . ' && (v:val =~? s:clock || l:serial && v:val =~? s:serial)')}
endfunction

" Whether a mark in the name says so: rst_n, rst_ni, aresetn, rst_an, rst_sys_n_sync,
" nrst, rstb, rst_l, rstz, rst_x, rst_bar.  rst_in, reset_in and rst_main are active high,
" and so are rst_l2, rst_b0 and rst_x2: a level, a bank, a lane.
let s:low = '\%(rst\|reset\)\%(\%(\d*bar\|\%([^_]*[^_aeiou]\)\=n\|[^_]*_\%(\w*_\)\=[as]\=n\)i\=\d*\|\%(\d*[blz]\|_[blxz]\)i\=\)\%(_\|$\)'
      \ . '\|\%(rst\|reset\).*_\%([blxz]\|bar\)\%(_\=i\)\=$\|\%(^\|_\)n_\=[as]\=\%(rst\|reset\)'
" a:1: the ports of the module.  The b of rstb is that of port B beside rsta, or beside
" clka or addra of a dual-port RAM: rstb has the level that rsta has.
function! cavim#tb#active_low(reset, ...) abort
  let l:ports = a:0 ? a:1 : []
  let l:twin = substitute(a:reset, '\c\%(rst\|reset\)\%(.*_\)\=\zsb\ze\%(_\|i\=$\)', 'a', '')
  let l:pair = index(l:ports, l:twin, 0, 1) >= 0
        \ || a:reset =~? '\%(rst\|reset\)b' && match(l:ports, '\c\%(clk\|clock\|addr\|address\)a\%(_\=i\)\=$') >= 0
  return (l:pair ? l:twin : a:reset) =~? s:low
endfunction

" The file of the testbench for the module at the cursor: beside the other
" testbenches when there is a tb directory, else beside the module.
function! cavim#tb#file_for(module) abort
  let l:dir = expand('%:p:h')
  for l:d in [l:dir . '/tb', fnamemodify(l:dir, ':h') . '/tb']
    if isdirectory(l:d)
      let l:dir = l:d
      break
    endif
  endfor
  return fnamemodify(l:dir . '/tb_' . tolower(cavim#names#plain(a:module)) . '.' . expand('%:e'), ':p:.')
endfunction

" Rows of cells, each column as wide as its widest cell, ending in a:end.
function! s:table(rows, end) abort
  let l:wide = {}
  for l:row in a:rows
    for l:i in range(len(l:row))
      let l:wide[l:i] = max([get(l:wide, l:i, 0), strlen(l:row[l:i])])
    endfor
  endfor
  return map(copy(a:rows), {_, row -> join(filter(map(copy(row),
        \ {i, v -> l:wide[i] ? v . repeat(' ', l:wide[i] - strlen(v)) : ''}), '!empty(v:val)'), ' ') . a:end})
endfunction

" [type, packed range, array dimensions] for the signal of port a:p.  The range
" is the written one when it needs only the parameters in a:known; a:types are the
" type parameters among them.
function! s:signal(p, known, types, verilog) abort
  let l:var = !a:verilog ? 'logic' : a:p.direction ==# 'input' ? 'reg' : 'wire'
  let l:var = a:p.direction ==# 'inout' ? 'wire' : l:var
  let [l:type; l:dims] = split(a:p.type, '\$')
  let l:own = matchstr(a:p.decl, '^\h\w*')
  if index(a:types, l:own) >= 0
    let l:range = substitute(matchstr(a:p.decl, '\[.*$'), '\_s\+', ' ', 'g')
    return [l:own, s:needs(l:range, a:known) ? matchstr(l:type, '\[.*$') : l:range, join(l:dims)]
  endif
  if a:p.bits && l:type !~# '^\%(logic\|reg\|bit\)\>'
    " A type of a package or the module; one without a name comes to bits.
    return l:type =~# '^\h[A-Za-z0-9_:]*$' ? [l:type, '', join(l:dims)]
          \ : [l:var, '[' . (a:p.bits - 1) . ':0]', '']
  endif
  if !a:p.bits && a:p.decl =~# '^\h[A-Za-z0-9_:]*$' && a:p.decl !~# '^\%(logic\|reg\|bit\|wire\)$'
    return [a:p.decl, '', join(l:dims)]
  endif
  let l:range = matchstr(l:type, '\[.*$')
  let l:decl = substitute(a:p.decl, '\_s\+', ' ', 'g')
  if l:decl =~# '^\%(\%(logic\|reg\|bit\|wire\)\>\)\= \=\%(\%(un\)\=signed\>\)\= \=\['
    if !s:needs(substitute(l:decl, '^[^[]*', '', ''), a:known)
      let l:range = matchstr(l:decl, '\[.*$')
    endif
  endif
  return [l:var . (get(a:p, 'signed', 0) ? ' signed' : ''), l:range, join(l:dims)]
endfunction

" Whether text names something beside the parameters in a:known, built-in types and
" what a package has.  An escaped name is none that the testbench has.
function! s:needs(text, known) abort
  if a:text =~# '\\\S'
    return 1
  endif
  let l:names = split(substitute(a:text, '"[^"]*"\|\$\h\w*\|\h\w*::\h\w*\|\d*''s\=[bodhBODH]\w\+', ' ', 'g'), '\W\+')
  return !empty(filter(l:names, 'v:val =~# "^\\h" && index(a:known, v:val) < 0'
        \ . ' && v:val !~# "^\\%(logic\\|bit\\|reg\\|byte\\|int\\|integer\\|shortint\\|longint\\|real\\|signed\\|unsigned\\)$"'))
endfunction

" A type parameter: the server gives it a type as its value.
function! s:is_type(param) abort
  return a:param.value =~# '^\h'
endfunction

let s:scoped = '^\h\w*::\h\w*$'
" The parameters {name: param} of an instance of module whose types a testbench can
" name (no typedef of the module around the instance), and its path; {}: there is none.
function! s:instance(module) abort
  let l:uri = cavim#lsp#buffer_uri()
  let l:index = cavim#instpath#index(l:uri, a:module)
  if !has_key(l:index, 'roots')
    return {}
  endif
  let l:paths = filter(cavim#instpath#find(l:uri, a:module, l:index).paths, 'v:val =~# "\\."')[0:15]
  let l:all = empty(l:paths) ? {} : cavim#width#query(l:uri, l:paths)
  for l:path in l:paths
    let l:params = get(get(l:all, l:path, {}), 'params', [])
    let l:types = filter(copy(l:params), 'has_key(v:val, "value") && s:is_type(v:val) && !empty(get(v:val, "override", ""))')
    if !empty(filter(copy(l:types), 'v:val.value =~# s:scoped')) && empty(filter(copy(l:types), 'v:val.value =~# "\\."'))
      let l:out = {'path': l:path, 'params': {}}
      for l:p in l:params
        let l:out.params[l:p.name] = l:p
      endfor
      return l:out
    endif
  endfor
  return {}
endfunction

" {name: type} as the text of the module declares its parameters, '' for one without a type.
function! s:declared(params, module) abort
  let l:reply = cavim#lsp#rpc('workspace/symbol', {'query': a:module}, {'handleError': 0})
  let l:found = get(l:reply, 'result', [])
  let l:found = type(l:found) == v:t_list ? filter(copy(l:found), 'v:val.kind == 2 && v:val.name ==# a:module') : []
  if empty(l:found)
    return {}
  endif
  let l:file = cavim#lsp#fname_from_uri(l:found[0].location.uri)
  let l:lines = bufloaded(cavim#lsp#file_bufnr(l:file)) ? getbufline(cavim#lsp#file_bufnr(l:file), 1, '$') : cavim#lsp#file_lines(l:file)
  let l:lines = l:lines[l:found[0].location.range.start.line :]
  let l:lines = l:lines[: match(l:lines, '\C^\s*endmodule\>')]
  " (One pass: `/* http://x */` is one comment.)
  let l:text = substitute(join(l:lines, "\n"), '"\%(\\.\|[^"\\]\)*"\|//[^\n]*\|/\*\_.\{-}\*/', '\=submatch(0)[0] ==# "\"" ? submatch(0) : " "', 'g')
  let l:text = join(filter(split(l:text, "\n"), 'v:val !~# "^\\s*`"'), ' ')
  let [l:out, l:type] = [{}, '']
  for l:p in a:params
    " `parameter mode_e A = SLOW, B = FAST`: B has the type of A.
    let l:name = cavim#names#text(l:p.name)
    let l:name = l:name[0] ==# '\' ? '\V' . escape(l:name, '\') . '\m' : '\<' . l:name . '\>'
    let l:decl = matchstr(l:text, '\C[^,;(=]*\ze' . l:name . '\s*\%(\[[^]]*\]\s*\)*=[^=]')
    if l:decl =~# '\S'
      let l:type = trim(substitute(l:decl, '\C^.*\<\%(localparam\|parameter\)\>', '', ''))
    endif
    let l:out[l:p.name] = l:type
  endfor
  return l:out
endfunction

" Whether type is, or may be, an enum: a name that is not the one of a struct.
function! s:may_be_enum(type) abort
  let l:name = matchstr(a:type, '^\%(\h\w*::\)*\zs\h\w*\ze\s*$')
  if empty(l:name) || l:name =~# '\C^\%(logic\|bit\|reg\|byte\|int\|integer\|shortint\|longint\|time\|real\|realtime\|shortreal\|string\|signed\|unsigned\)$'
    return 0
  endif
  let l:reply = cavim#lsp#rpc('workspace/symbol', {'query': l:name}, {'handleError': 0})
  let l:found = get(l:reply, 'result', [])
  return type(l:found) != v:t_list || empty(filter(copy(l:found), 'v:val.kind == 23 && v:val.name ==# l:name'))
endfunction

" The parameters of the module worth one of the testbench: [{'name', 'port': its name in
" the module, 'text', 'type': a type parameter, 'note': comment}].  A type is that of an instance in the project when
" that has a name everywhere, as the default (`logic`) mostly stands for a struct.
" signals: the names that the ports have in the testbench.
function! s:parameters(params, module, taken, signals, verilog) abort
  let l:out = []
  let l:known = []
  let l:types = filter(copy(a:params), '!get(v:val, "local", 0) && s:is_type(v:val)')
  let l:inst = empty(l:types) || a:verilog ? {} : s:instance(a:module)
  let l:cell = matchstr(get(l:inst, 'path', ''), '[^.]*$')
  let l:declared = s:declared(a:params, a:module)
  for l:p in a:params
    if get(l:p, 'local', 0) || empty(l:p.default) || index(a:taken, l:p.name) >= 0
      continue
    endif
    let l:type = s:is_type(l:p)
    let l:there = get(get(l:inst, 'params', {}), l:p.name, {})
    let l:has = get(l:there, 'override', '')
    let l:needs = s:needs(l:p.default, l:known)
    let l:text = l:needs ? l:p.value : substitute(l:p.default, '\_s\+', ' ', 'g')
    let l:note = ''
    if l:type && a:verilog
      continue
    elseif l:type && !empty(l:has) && l:there.value =~# s:scoped
      let l:text = l:there.value
    elseif l:type && (l:text =~# '\.' || l:text =~# '^logic$')
      let [l:text, l:note] = ['logic', ' // TODO: the type']
    elseif !empty(l:has) && l:p.default =~# '::'
      let l:note = ' // ' . l:cell . ' has ' . substitute(l:has, '\_s\+', ' ', 'g')
    endif
    " The module keeps a default that is a pattern (it needs a type around it) or the
    " bits of a name that the testbench does not see: an enum takes no bits, and not
    " even its own label through a parameter without a type (few bits: an enum).  A
    " plain number as the default is none.
    if empty(l:text) || l:text =~# '^''{' || l:needs && l:text =~# '^\d\+''s\=[bh]'
          \ || l:text =~# s:scoped && !l:type && l:p.value =~# '^[1-8]''[bh]'
          \ || !l:type && (l:needs || l:p.default =~# '::') && s:may_be_enum(get(l:declared, l:p.name, ''))
      continue
    endif
    let l:name = s:own_name(l:p.name, map(copy(a:params), 'v:val.name') + map(copy(l:out), 'v:val.name') + a:taken + a:signals)
    call extend(l:known, l:name ==# l:p.name ? [l:name] : [])
    call add(l:out, {'name': l:name, 'port': l:p.name, 'text': l:text, 'type': l:type, 'note': l:note})
  endfor
  return l:out
endfunction

" The testbench's name for name of the DUT: the same one, or for an escaped name a plain
" one that is not among taken.
function! s:own_name(name, taken) abort
  let l:name = cavim#names#plain(a:name)
  while l:name !=# a:name && index(a:taken, l:name) >= 0
    let l:name .= '_x'
  endwhile
  return l:name
endfunction

" The name of a signal of the testbench that no port of the DUT has.
function! s:free(name, dut) abort
  let l:ports = map(a:dut.ports + get(a:dut, 'interfaces', []), 'v:val.name')
  let l:name = a:name
  while index(l:ports, l:name) >= 0
    let l:name = 'tb_' . l:name
  endwhile
  return l:name
endfunction

" The lines of template a:lines filled in for module a:module, or a:lines.
function! cavim#tb#fill(lines, module) abort
  let l:at = match(a:lines, '\${CV_DUT}}\= \+\h\w* *($')
  let l:end = l:at < 0 ? -1 : match(a:lines, '^);', l:at)
  let l:todo = match(a:lines, 'TODO: one line per DUT port')
  if l:end < 0 || l:todo < 0 || empty(a:module) || empty(cavim#lsp#server())
        \ || index(cavim#inst#modules(a:module), a:module) < 0
    return a:lines
  endif
  let l:dut = deepcopy(get(cavim#width#query(cavim#lsp#buffer_uri(), [a:module]), a:module, {}))
  if empty(get(l:dut, 'ports', []))
    return a:lines
  endif
  " From here on `name` is the signal of the testbench and `port` the name in the DUT.
  let l:all = l:dut.ports + get(l:dut, 'interfaces', [])
  let l:names = map(copy(l:all), 'v:val.name')
  for l:p in l:all
    let l:p.port = l:p.name
    let l:p.name = s:own_name(l:p.port, l:names + map(copy(get(l:dut, 'params', [])), 'v:val.name'))
    let l:names += l:p.name ==# l:p.port ? [] : [l:p.name]
  endfor
  let l:v = expand('%:e') =~# '^vh\=$'
  let l:c = cavim#tb#clocks(l:dut.ports)
  let l:ports = map(copy(l:dut.ports), 'v:val.name')
  " Each reset is released on its clock: the one at the same place, else the first.
  let l:its = {}
  for l:i in range(len(l:c.resets))
    let l:its[l:c.resets[l:i]] = get(l:c.clocks, l:i, get(l:c.clocks, 0, 'clk'))
  endfor
  " An active-high reset is rst_n here and inverted at the DUT, or a port rst_n is
  " the first reset, with its clock.
  let l:high = !empty(l:c.resets) && !cavim#tb#active_low(l:c.resets[0], l:ports)
  if l:high && index(l:c.resets, 'rst_n') > 0
    let l:high = 0
    for [l:list, l:first] in [[l:c.resets, 'rst_n'], [l:c.clocks, l:its.rst_n]]
      if index(l:list, l:first) > 0
        call insert(l:list, remove(l:list, index(l:list, l:first)))
      endif
    endfor
  endif
  let l:clk = empty(l:c.clocks) ? s:free('clk', l:dut) : l:c.clocks[0]
  let l:rst = empty(l:c.resets) || l:high ? s:free('rst_n', l:dut) : l:c.resets[0]
  let l:taken = ['CLK_PERIOD', 'DLY', 'clk', 'rst_n', l:clk, l:rst]
  let l:params = s:parameters(get(l:dut, 'params', []), a:module, l:taken, map(copy(l:all), 'v:val.name'), l:v)
  let l:known = map(copy(l:params), 'v:val.name')
  let l:types = map(filter(copy(l:params), 'v:val.type'), 'v:val.name')

  let [l:signals, l:conns, l:start] = [[], [], []]
  for l:p in l:dut.ports
    let l:expr = l:p.name
    if l:p.name ==# get(l:c.resets, 0, '') && l:high
      let l:expr = '~' . l:rst
    elseif index(l:c.clocks + l:c.resets, l:p.name) < 0
      let l:signal = s:signal(l:p, l:known, l:types, l:v)
      call add(l:signals, l:signal[0:1] + [l:p.name, l:signal[2]])
      if l:p.direction ==# 'input'
        let l:cast = l:signals[-1][0]
        call add(l:start, '    ' . l:p.name . ' = ' . (l:v ? '0' : !empty(l:signals[-1][3]) ? "'{default: '0}"
              \ : l:cast =~# '^logic\>' || !empty(l:signals[-1][1]) ? "'0" : l:cast . "'(0)") . ';')
      endif
    endif
    call add(l:conns, [l:p.port, l:expr])
  endfor
  for l:i in get(l:dut, 'interfaces', [])
    call add(l:signals, ['// TODO: port ' . l:i.name . ' is an interface, ' . l:i.type, '', '', ''])
    call add(l:conns, [l:i.port, l:i.name])
  endfor

  " ---- the clocks and resets after the first
  let [l:more, l:periods] = [[], []]
  let l:declared = [l:clk, l:rst]
  for l:i in range(1, max([0, len(l:c.clocks) - 1]))
    let l:name = l:c.clocks[l:i]
    let l:period = toupper(l:name) . '_PERIOD' . (l:name ==? 'clk' ? '2' : '')
    call add(l:declared, l:name)
    call add(l:periods, 'parameter ' . l:period . ' = ' . get(['7.4', '12.2', '16.6', '23.8'], l:i - 1, '28.6') . '; // ns')
    let l:more += ['', '// ' . l:name . ' has its own period: no fixed phase to ' . l:clk . '.',
          \ 'initial begin', '    ' . l:name . " = 1'b0;", '    forever begin',
          \ '        #(' . l:period . ' / 2.0) ' . l:name . ' = ~' . l:name . ';', '    end', 'end']
  endfor
  for l:i in range(1, max([0, len(l:c.resets) - 1]))
    let l:name = l:c.resets[l:i]
    let l:low = cavim#tb#active_low(l:name, l:ports)
    let l:on = empty(l:c.clocks) ? l:clk : l:its[l:name]
    call add(l:declared, l:name)
    let l:more += ['', 'initial begin', '    ' . l:name . " = 1'b" . !l:low . ';', '    repeat (5) begin',
          \ '        @(posedge ' . l:on . ');', '    end',
          \ '    @(negedge ' . l:on . ') ' . l:name . " = 1'b" . l:low . ';', 'end']
  endfor

  " ---- the text
  let l:out = []
  for l:n in range(len(a:lines))
    let l:line = substitute(substitute(a:lines[l:n], '\C\<clk\>', l:clk, 'g'), '\C\<rst_n\>', l:rst, 'g')
    if l:n == l:at
      let l:cell = cavim#names#text(a:module)
      let l:head = [l:cell . ' U_DUT (']
      if !empty(l:params)
        let l:head = [l:cell . ' #('] + s:connections(map(copy(l:params), '[v:val.port, v:val.name]')) + [') U_DUT (']
      endif
      let l:out += s:plain(l:head + s:connections(l:conns) + [');'])
    elseif l:n > l:at && l:n <= l:end
      continue
    elseif l:n == l:todo
      let l:rows = s:table(filter(copy(l:signals), '!empty(v:val[2])'), ' ;')
      let l:out += s:plain(l:rows + map(filter(copy(l:signals), 'empty(v:val[2])'), 'v:val[0]'))
    elseif a:lines[l:n] =~# '^\s*\%(logic\|reg\)\s\+clk\s*;'
      let l:out += s:table(map(copy(l:declared), '[l:v ? "reg " : "logic ", v:val]'), ' ;')
    elseif a:lines[l:n] =~# '^\s*\%(logic\|reg\)\s\+rst_n\s*;'
      continue
    else
      call add(l:out, l:line)
      if a:lines[l:n] =~# '^\s*parameter\s\+CLK_PERIOD\>'
        let l:out += l:periods
      elseif a:lines[l:n] =~# '^\s*parameter\s\+DLY\>'
        let l:out += s:plain(s:table(map(copy(l:params), '["parameter " . (v:val.type ? "type " : "") . v:val.name,'
              \ . ' "= " . v:val.text . ";" . v:val.note]'), ''))
      endif
      if a:lines[l:n] ==# 'end' && !empty(l:more) && match(a:lines, '^// DUT signals', l:n) >= 0
            \ && match(a:lines, '^end$', l:n + 1) > l:todo
        let l:out += l:more
      endif
      if l:line =~# '^initial begin$' && l:n > l:end && !empty(l:start)
        let l:out += l:start
        let l:start = []
      endif
    endif
  endfor
  return l:out
endfunction

function! s:connections(pairs) abort
  let l:rows = s:table(map(copy(a:pairs), '["." . cavim#names#text(v:val[0]), "(" . v:val[1]]'), ')')
  return map(l:rows, {i, v -> '    ' . v . (i < len(l:rows) - 1 ? ',' : '')})
endfunction

" Text that a snippet shall not read as its own marks; no spaces at the end.
function! s:plain(lines) abort
  return map(a:lines, 'escape(substitute(v:val, "\\s\\+$", "", ""), "\\$}")')
endfunction

" Project interface profiles. Directions are relative to the master/source.
" Required fields describe a useful baseline, not protocol certification.
let s:profiles = {
      \ 'axi': ['awaddr awvalid awready wdata wstrb wvalid wready bresp bvalid bready araddr arvalid arready rdata rresp rvalid rready',
      \         'awid awlen awsize awburst awlock awcache awprot awqos awregion awuser awatop wid wlast wuser arid arlen arsize arburst arlock arcache arprot arqos arregion aruser',
      \         'awready wready bid bresp bvalid buser arready rid rdata rresp rlast rvalid ruser'],
      \ 'apb': ['paddr psel penable pwrite pwdata prdata pready', 'pprot pstrb pwakeup pauser pwuser',
      \         'prdata pready pslverr pruser pbuser'],
      \ 'axis': ['tdata tvalid tready', 'tlast tkeep tstrb tid tdest tuser', 'tready'],
      \ 'stream': ['data valid ready', 'last keep strb id dest user sof eof sol eol', 'ready'],
      \ 'generic': ['', '', '']}
let s:widths = {'bresp': 2, 'rresp': 2, 'awburst': 2, 'arburst': 2,
      \ 'awsize': 3, 'arsize': 3, 'awprot': 3, 'arprot': 3, 'pprot': 3,
      \ 'awlen': 8, 'arlen': 8, 'awcache': 4, 'arcache': 4, 'awregion': 4,
      \ 'arregion': 4, 'awqos': 4, 'arqos': 4}
for s:key in split('awvalid awready wvalid wready wlast bvalid bready arvalid arready rvalid rready rlast awlock arlock psel penable pwrite pready pslverr pwakeup valid ready last sof eof sol eol tvalid tready tlast')
  let s:widths[s:key] = 1
endfor
" AXI3 spells these narrower / wider than AXI4.
let s:axi3 = {'awlen': 4, 'arlen': 4, 'awlock': 2, 'arlock': 2}
let s:lanes = {'wstrb': 'wdata', 'pstrb': 'pwdata', 'tstrb': 'tdata', 'tkeep': 'tdata', 'keep': 'data', 'strb': 'data'}

function! s:detect(group, fields) abort
  " A name alone is not enough: s_axis_desc_valid/_ready/_addr is a plain
  " handshake, and asking it for tdata/tvalid/tready is noise.
  let l:name = matchstr(tolower(a:group), '\C\%(^\|_\)\zs\%(axis\|axi\|apb\|stream\)\ze\%(_\|$\|\d\)')
  if !empty(l:name) && !empty(filter(split(join(s:profiles[l:name])), 'has_key(a:fields, v:val)'))
    return l:name
  endif
  for l:key in ['axi','apb','axis'] + (has_key(a:fields, 'valid') && has_key(a:fields, 'ready') ? ['stream'] : [])
    for l:f in split(s:profiles[l:key][0])
      if has_key(a:fields, l:f) && l:f =~# 'valid$\|^p\%(sel\|enable\|ready\)$'
        return l:key
      endif
    endfor
  endfor
  return 'generic'
endfunction

function! s:role(group, fields, profile) abort
  let l:role = matchstr(tolower(a:group), '\C\%(^\|_\)\zs\%(mst\|slv\|in\|out\)\d*$')
  if !empty(l:role)
    return l:role =~# '^\%(mst\|out\)' ? 'mst' : 'slv'
  endif
  for l:f in split(a:profile[0])
    if has_key(a:fields, l:f)
      return (a:fields[l:f].direction ==# 'output') != (index(split(a:profile[2]), l:f) >= 0) ? 'mst' : 'slv'
    endif
  endfor
  return 'unknown'
endfunction

" clk_en, dla_clk_ovr_on_sync: a word behind clk that makes it a control of a
" clock.  clk_i, clk_core, clk_div2 are clocks.
let s:clock_control = '\%(clk\|clock\)\%(_\w\+\)\=_\%(en\|ena\|enable\|dis\|disable\|ovr\|override\|on\|off\|gate\|gating\|cg\|sel\|select\|mux'
      \ . '\|req\|ack\|valid\|vld\|ready\|rdy\|stop\|start\|bypass\|mode\|cfg\|lock\|locked\|ok\|good\)\%(_\|$\)'

function! cavim#protocol#clock_control(name) abort
  return a:name =~? s:clock_control
endfunction

" The clock inputs that may belong to group (or the port) of a module.
function! s:clock_ports(ports, group) abort
  " s_axis_rx: s_axis_rx_clk, s_axis_clk, s_clk, then the module's clk.
  let l:bases = [a:group . '_']
  while l:bases[-1] =~# '_.*_$'
    call add(l:bases, substitute(l:bases[-1], '_[^_]*_$', '_', ''))
  endwhile
  let l:inputs = filter(copy(a:ports), 'v:val.direction ==# "input" && v:val.bits == 1')
  for l:base in l:bases + ['']
    let l:ports = filter(copy(l:inputs), 'v:val.name =~? "^\\%(i_\\)\\=" . l:base . "[ahp]\\=clk\\%(_i\\|_in\\)\\=$"')
    if !empty(l:ports)
      break
    endif
  endfor
  if empty(l:ports)
    " A module with a single clock of any name.
    let l:ports = filter(l:inputs, 'v:val.name =~? "\\%(^\\|_\\)[ahp]\\=\\%(clk\\|clock\\)\\%(_\\|$\\)" && v:val.name !~? s:clock_control')
  endif
  return l:ports
endfunction

" The name of the only one, or ''.
function! cavim#protocol#clock_port(ports, name) abort
  let l:ports = s:clock_ports(a:ports, a:name)
  return len(l:ports) == 1 ? l:ports[0].name : ''
endfunction

" Trace only plain scalar clock connections up to the common parent.
function! s:clock(leg, group, domains) abort
  let l:leaf = a:leg[-1].child
  let l:key = l:leaf.path . '.' . a:group
  if has_key(a:domains, l:key)
    let l:id = a:domains[l:key]
    if type(l:id) != v:t_string || empty(trim(l:id))
      throw 'Group: invalid clock_domains entry for ' . l:key
    endif
    return 'domain:' . trim(l:id)
  endif
  let l:ports = s:clock_ports(l:leaf.ports, a:group)
  for l:i in reverse(range(len(a:leg)))
    if len(l:ports) != 1 || l:ports[0].direction !=# 'input' || l:ports[0].bits != 1
      return 'unknown'
    endif
    let l:a = get(l:ports[0], 'actual', {})
    let l:net = get(l:a, 'expr', '')
    if l:net !~# '^[a-zA-Z_][a-zA-Z0-9_$]*$' || get(l:a, 'implicit', 1) || l:a.bits != 1
      return 'unknown'
    endif
    if l:i == 0
      return 'net:' . l:net
    endif
    let l:ports = filter(copy(a:leg[l:i-1].child.ports), 'v:val.name ==# l:net')
  endfor
  return 'unknown'
endfunction

" reg and logic are one 4-state type, and [0:0] (a width parameter of 1) is a
" scalar on the wire.
function! cavim#protocol#type(port) abort
  let l:t = substitute(a:port.type, '\C^reg\>', 'logic', '')
  return a:port.bits == 1 ? substitute(l:t, '\s*\[\(\d\+\):\1\]$', '', '') : l:t
endfunction

function! s:issue(result, field, msg) abort
  let a:result.errors[a:field] = get(a:result.errors, a:field, []) + [a:msg]
endfunction

function! s:endpoint(result, endpoint, profile) abort
  let l:e = a:endpoint
  let l:missing = filter(split(a:profile[0]), '!has_key(l:e.fields, v:val)')
  " A command stream names its payload (addr, len, tag) instead of data.
  if l:missing ==# ['data'] && !empty(filter(keys(l:e.fields), 'index(split(join(a:profile)), v:val) < 0'))
    let l:missing = []
  endif
  if !empty(l:missing)
    call add(a:result.warnings, l:e.path . ' missing ' . join(l:missing, ','))
  endif
  let l:reverse = split(a:profile[2])
  let l:known = split(join(a:profile))
  " An interconnect packs N interfaces in one group (N valid bits, 2N burst
  " bits, ...): only when every fixed-width field is the same multiple.
  let l:ratio = map(filter(keys(l:e.fields), 'index(l:known, v:val) >= 0 && has_key(s:widths, v:val)'),
        \ 'l:e.fields[v:val].bits * 1.0 / s:widths[v:val]')
  let l:lanes = len(l:ratio) > 2 && len(uniq(sort(copy(l:ratio), 'f'))) == 1 && l:ratio[0] >= 1
        \ ? float2nr(l:ratio[0]) : 1
  for [l:f,l:p] in items(l:e.fields)
    let l:where = l:e.path . '.' . l:f
    if index(l:known, l:f) >= 0
      let l:dir = (l:e.role ==# 'mst') != (index(l:reverse, l:f) >= 0) ? 'output' : 'input'
      if l:e.role !=# 'unknown' && l:p.direction !=# l:dir
        call s:issue(a:result, l:f, l:where . ' direction conflict: expected ' . l:dir)
      endif
      let l:want = get(s:widths, l:f, 0) * l:lanes
      if l:want && l:p.bits != l:want && l:p.bits != get(s:axi3, l:f, 0) * l:lanes
        call s:issue(a:result, l:f, printf('%s width conflict: %d expected %d', l:where, l:p.bits, l:want))
      endif
      let l:data = get(s:lanes, l:f, '')
      if has_key(l:e.fields, l:data) && l:p.bits != (l:e.fields[l:data].bits + 7) / 8
        call s:issue(a:result, l:f, l:where . ' width conflict with ' . l:data . ' byte lanes')
      endif
    endif
    " A constant tie-off (.tdest(0), .tkeep('1)) is written on purpose.
    if has_key(l:p, 'actual') && l:p.actual.expr !~# '^\%(\d*\s*''[sS]\=[bBoOdDhH]\=\)\=\s*[0-9a-fA-FxXzZ_]\+$'
      " {4{1'b0}} is a 2-state value; an input port takes it unchanged.
      let l:a = l:p.direction ==# 'input' ? extend({'type': substitute(l:p.actual.type, '\C^bit\>', 'logic', '')},
            \ l:p.actual, 'keep') : l:p.actual
      if l:a.implicit || l:p.bits != l:a.bits || cavim#protocol#type(l:p) !=# cavim#protocol#type(l:a) || l:p.signed != l:a.signed
        call s:issue(a:result, l:f, printf('%s implicit net/conversion: formal %s (%d), actual %s (%d)',
              \ l:where, l:p.type, l:p.bits, l:a.type, l:a.bits))
      endif
    endif
  endfor
endfunction

function! cavim#protocol#check(legs, groups, maps, requested) abort
  let l:r = {'errors': {}, 'warnings': [], 'endpoints': [], 'domains': deepcopy(cavim#config().clock_domains)}
  if type(l:r.domains) != v:t_dict
    throw 'Group: clock_domains must be a dictionary'
  endif
  let l:kind = a:requested
  for l:i in range(len(a:legs))
    let l:leg = a:legs[l:i]
    let l:g = a:groups[l:i]
    let l:path = l:leg[-1].child.path . '.' . l:g
    let l:fields = {}
    for [l:k,l:v] in items(a:maps[l:i])
      if has_key(l:fields, tolower(l:k))
        throw 'Group: duplicate field ' . l:path . '.' . l:k
      endif
      let l:fields[tolower(l:k)] = l:v.port
    endfor
    if empty(l:fields)
      throw 'Group: no matching fields at ' . l:path
    endif
    let l:auto = s:detect(l:g, l:fields)
    if l:auto !=# 'generic'
      if !empty(l:kind) && l:auto !=# l:kind
        throw 'Group: protocol conflict ' . l:kind . '/' . l:auto
      endif
      let l:kind = l:auto
    endif
    call add(l:r.endpoints, {'path': l:path, 'fields': l:fields, 'clock': s:clock(l:leg, l:g, l:r.domains)})
  endfor
  let l:kind = empty(l:kind) ? 'generic' : l:kind
  if !has_key(s:profiles, l:kind)
    throw 'Group: expected axi, apb, axis or stream'
  endif
  let l:profile = s:profiles[l:kind]
  let l:roles = []
  for l:e in l:r.endpoints
    let l:e.role = s:role(a:groups[len(l:roles)], l:e.fields, l:profile)
    call add(l:roles, l:e.role)
    call s:endpoint(l:r, l:e, l:profile)
  endfor
  let l:clocks = map(copy(l:r.endpoints), 'v:val.clock')
  let l:r.cross = len(l:clocks) == 2 && index(l:clocks, 'unknown') < 0 && l:clocks[0] !=# l:clocks[1]
  let l:r.header = [toupper(l:kind) . ' ' . join(l:roles, '/') . ' | clocks ' . join(l:clocks, ' / ')
        \ . (l:r.cross ? ' | CDC plan required' : '')]
  if l:kind !=# 'generic' && len(l:roles) == 2 && l:roles[0] ==# l:roles[1] && l:roles[0] !=# 'unknown'
    call s:issue(l:r, '', 'role conflict: ' . join(l:roles, '/'))
  endif
  return l:r
endfunction

function! cavim#protocol#approve(check) abort
  if has_key(a:check.errors, '')
    throw 'Group: ' . join(a:check.errors[''])
  endif
  if !a:check.cross
    return 1
  endif
  let l:plan = trim(cavim#ui#input('CDC plan (empty cancels, no synchronizer generated): '))
  return !empty(l:plan) && cavim#ui#confirm(a:check.header[0] . "\nCDC plan: " . l:plan
        \ . "\nApply direct wiring only?", "&Apply\n&Cancel", 2, 1)
endfunction

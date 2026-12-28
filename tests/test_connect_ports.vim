" Connect's port menus on connect_ports:
" top.u_src (src) and top.u_dst (dst).  The menus show each port's direction,
" width on the instance and current connection; destination inputs come free
" first, then tied, then connected, those matching the source's width first
" in each.  A new port only comes from the explicit "+ New port" entry: a
" typed filter that matches nothing, a bad or taken name and cancelling all
" leave every file as it was.
execute 'source' fnameescape(expand('<sfile>:p:h') . '/lib.vim')
set nomore

let s:dir = TCopyFixture('connect_ports')
let s:files = ['top.sv', 'src.sv', 'dst.sv']
function! s:disk() abort
  let l:out = {}
  for l:f in s:files
    let l:out[l:f] = readfile(s:dir . '/' . l:f)
  endfor
  return l:out
endfunction
let s:orig = s:disk()
function! s:unchanged(tag) abort
  silent! wall
  call TEqual(s:disk(), s:orig, a:tag . ': no file changed')
  call TFalse(&modified, a:tag . ': top buffer unchanged')
endfunction

execute 'edit' s:dir . '/top.sv'
call TTrue(TWaitForServer(), 'server ready')
for s:i in range(200)
  let s:r = cavim#lsp#execute('lazyverilog.connectInfo', [cavim#lsp#buffer_uri(), 'lazy'])
  let s:mods = s:r.ok && type(s:r.result) == v:t_dict ? get(s:r.result, 'modules', {}) : {}
  if len(filter(['top', 'src', 'dst'], 'has_key(s:mods, v:val)')) == 3
    break
  endif
  sleep 100m
endfor

" ---- the source menu: outputs with width and connection, by name ---------------
call cavim#config_set({'test_selects': [], 'test_confirms': [], 'test_inputs': []})
call cavim#connect#start('src', 'dst')
call TEqual(g:cavim_last_select, [
      \ 'o_data  output  [7:0] 8b  unconnected',
      \ 'o_flag  output  1b  unconnected',
      \ 'o_used  output  [7:0] 8b  connected w_used',
      \ '+ New port (add an output to src)'], 'source menu: outputs, width, connection; no Back on the first step')
call TEqual(g:cavim_last_select_prompt, 'Source output port of top.u_src:', 'source menu title')

" ---- the destination menu: free and matching first ------------------------------
call cavim#config_set({'test_selects': ['o_data'], 'test_confirms': [], 'test_inputs': []})
call cavim#connect#start('src', 'dst')
call TEqual(g:cavim_last_select, [
      \ 'i_free8  input  [7:0] 8b  unconnected',
      \ 'i_free4  input  [3:0] 4b  unconnected  WIDTH 4!=8',
      \ "i_tied8  input  [7:0] 8b  tied 8'd0",
      \ 'i_conn8  input  [7:0] 8b  connected w_used',
      \ 'i_clk  input  1b  connected i_clk  WIDTH 1!=8',
      \ '+ New port (add an input to dst)',
      \ '< Back'], 'destination menu: free and matching first, then tied, then connected')
call TEqual(g:cavim_last_select_prompt,
      \ 'Destination input port of top.u_dst (source is 8b; free and matching first):', 'destination menu title')
call TMatch(execute('messages'), 'Connect cancelled', 'Esc in the menu cancels')
call s:unchanged('menu cancelled')

" ---- a filter that matches nothing does not create a port -------------------------
" The real menu: o_data, then `i_hld` matches no input and <CR> cancels.
let s:cfg = copy(g:cavim)
for s:k in ['test_selects', 'test_confirms', 'test_inputs']
  call remove(g:cavim, s:k)
endfor
messages clear
call feedkeys("o_data\ri_hld\r", 't')
call cavim#connect#start('src', 'dst')
call TMatch(execute('messages'), 'Connect cancelled', 'no match: cancelled')
call TEqual(cavim#ui#menu_popup(), 0, 'no match: menu closed')
call s:unchanged('no match')
" <C-E> (the generic picker's "use the typed name") is no way in either.
messages clear
call feedkeys("o_data\ri_hld\<C-E>\<Esc>\<F3>", 't')
call cavim#connect#start('src', 'dst')
call TMatch(execute('messages'), 'Connect cancelled', 'Ctrl-E: no new port, cancelled')
call s:unchanged('Ctrl-E')
call cavim#config_set({'test_selects': [], 'test_confirms': [], 'test_inputs': []})

" ---- + New port: a typo, a taken name, nothing typed, then cancel ----------------
" Each wrong answer returns to the menu; Esc there changes nothing.
call cavim#config_set({'test_selects': ['o_data', '+ New port', '+ New port', '+ New port', -1],
      \ 'test_confirms': [], 'test_inputs': ['i hold', 'i_free4', '']})
messages clear
call cavim#connect#start('src', 'dst')
let s:msgs = execute('messages')
call TMatch(s:msgs, "'i hold' is not a port name", 'typo refused')
call TMatch(s:msgs, "dst already has a port 'i_free4'; pick it from the list", 'taken name refused')
call TMatch(s:msgs, 'Connect cancelled', 'then cancelled')
call TEqual([g:cavim.test_selects, g:cavim.test_inputs], [[], []], 'all answers used')
call TEqual(g:cavim_last_input, {'prompt': 'New input port on dst (every dst instance gets it): ', 'default': 'i_data'}, 'new port prompt, a name offered')
call s:unchanged('new port abandoned')

" ---- + New port cancelled at the preview ------------------------------------------
call cavim#config_set({'test_selects': ['o_data', '+ New port'], 'test_confirms': [0],
      \ 'test_inputs': ['i_new']})
call cavim#connect#start('src', 'dst')
call TMatch(join(g:cavim_last_confirm_preview, "\n"), 'add input .*\<i_new to dst', 'preview adds i_new to dst')
call s:unchanged('new port, preview cancelled')

" ---- picking an existing free input -----------------------------------------------
call cavim#config_set({'test_selects': ['o_data', 'i_free8'], 'test_confirms': [1],
      \ 'test_inputs': []})
messages clear
call cavim#connect#start('src', 'dst')
call TMatch(execute('messages'), 'Connect: applied', 'applied')
call TEqual(g:cavim.test_confirms, [], 'only the preview asked (no replacement)')
silent! wall
let s:top = join(readfile(s:dir . '/top.sv'), "\n")
" Recommended name: top's nets carry w_, u_src is src, o_data is data.
call TMatch(s:top, '\.o_data\s*(w_src_data)', 'u_src.o_data drives w_src_data')
call TMatch(s:top, '\.i_free8\s*(w_src_data)', 'u_dst.i_free8 reads it')
call TMatch(s:top, 'logic\s*\[7:0\]\s*w_src_data;', 'an 8-bit wire')
call TEqual(readfile(s:dir . '/dst.sv'), s:orig['dst.sv'], "dst's interface unchanged")
call TEqual(readfile(s:dir . '/src.sv'), s:orig['src.sv'], "src's interface unchanged")

call TDone('test_connect_ports')

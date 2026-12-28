" Compare one source statement with the actual hardware under two
" parameterizations. No background compilation and no saved edits required.
execute 'source' fnameescape(expand('<sfile>:p:h') . '/lib.vim')
set nomore columns=180
call cavim#config_set({'favorites_dir': tempname()})
let s:dir = TCopyFixture('tree_elab')
execute 'edit' fnameescape(s:dir . '/top.sv')
let s:src = win_getid()
call TTrue(TWaitForServer(), 'server ready')
let s:uri = cavim#lsp#buffer_uri()
for s:i in range(100)
  let s:r = cavim#lsp#execute('lazyverilog.connectInfo', [s:uri, 'lazy'])
  if s:r.ok && type(s:r.result) == v:t_dict && has_key(get(s:r.result, 'modules', {}), 'leaf')
    break
  endif
  sleep 100m
endfor
RtlTree
let s:tb = cavim#ui#find_buffer('CavimRtlTree')
let s:tw = cavim#ui#window_for_buffer(s:tb)
function! s:paths() abort
  let l:data = getbufvar(s:tb, 'cavim_rtltree_line_data')
  return map(range(3, len(l:data)-1), 'cavim#instpath#tree_path(l:data, v:val)')
endfunction
call TTrue(index(s:paths(), 'top.u_plic.u_gateway') >= 0, 'source view remains available')
call win_execute(s:tw, 'RtlTreeElab align')
call TMatch(getbufline(s:tb, 1)[0], '^RtlTreeElab ', 'distinct header')
let s:expected = ['top', 'top.u_plic', 'top.u_disabled', 'top.u_disabled.bypass.u_idle',
      \ 'top.u_lane[2]', 'top.u_lane[3]']
for s:i in range(1, 16)
  call add(s:expected, printf('top.u_plic.enabled.source_gen[%d].u_gateway', s:i))
endfor
call TEqual(sort(s:paths()), sort(s:expected), 'only active instances with declared bounds')
let s:path = 'top.u_plic.enabled.source_gen[16].u_gateway'
call win_gotoid(s:tw)
call cursor(index(s:paths(), s:path) + 4, 1)
call TTrue(stridx(getline('.'), 'source_gen[16]') >= 0, 'hardware path visible even with hidden source names')
normal K
let s:popup = popup_list()[0]
call TEqual(getbufline(winbufnr(s:popup), 1)[0], s:path . ' (leaf)', 'width of generated instance')
call popup_close(s:popup)
call cavim#instpath#tree_yank()
call TEqual(getreg('"'), s:path, 'Y keeps scope and index')
call cavim#tree#jump('')
call TEqual([win_getid(), expand('%:t'), line('.')], [s:src, 'leaf.sv', 1], 'jump to definition')
call search('o_irq')
CvPath
call TEqual(getreg('"'), s:path, 'window remembers hardware instance')
CvDriver o_irq
call TMatch(getloclist(0, {'title': 1}).title, 'source_gen\[16\]\.u_gateway\.o_irq', 'trace follows tree path')
call TMatch(getloclist(0)[0].text, "constant 1'b0", 'constant driver on generated leaf')
lclose
CvFav
call TEqual(map(cavim#fav#load(resolve(s:dir)), 'v:val.path . "." . v:val.signal'),
      \ [s:path . '.o_irq'], 'favourite uses hardware path')
execute 'edit' fnameescape(s:dir . '/bank.sv')
RtlTreeElab
call TMatch(getbufline(s:tb, 1)[0], 'submodule defaults', 'relative root explicit')
call TEqual(s:paths(), ['bank', 'bank.bypass.u_idle'], 'standalone parameter defaults')
" With a top in lazyverilog.toml the title says where the whole tree is.
let s:toml = readfile(s:dir . '/lazyverilog.toml')
call writefile(insert(copy(s:toml), 'top = "top"', 1), s:dir . '/lazyverilog.toml')
RtlTreeElab
call TMatch(getbufline(s:tb, 1)[0], '^RtlTreeElab \[submodule defaults; whole tree: in top\] (', 'where the whole tree is')
call writefile(s:toml, s:dir . '/lazyverilog.toml')
execute 'edit' fnameescape(s:dir . '/top.sv')
RtlTreeElab
call cavim#config_set({'test_selects': [], 'test_inputs': ['unused'], 'test_confirms': []})
for s:p in [s:path, 'top.u_plic.u_gateway', 'top.u_lane']
  messages clear
  execute 'Connect ' . s:p . '.o_irq bank'
  call TMatch(execute('messages'), 'read-only\|generated or arrayed', 'protect ' . s:p)
  call TEqual(g:cavim.test_inputs, ['unused'], 'no wire or port prompt')
endfor
call TTrue(!&modified, 'no writes')
call setline(2, substitute(getline(2), 'COUNT(17)', 'COUNT(4)', ''))
call win_execute(s:tw, 'call cavim#tree#refresh()')
call TEqual(len(filter(s:paths(), 'v:val =~# "source_gen"')), 3, 'refresh sees unsaved parameter')
call TTrue(&modified, 'refresh never saves')
call setline(4, '    missing u_unknown ();')
RtlTreeElab
call TMatch(join(getbufline(s:tb, 1, '$')), '<incomplete>', 'unknown module marks incomplete tree')
RtlTree
call TMatch(getbufline(s:tb, 1)[0], '^RtlTree ', 'back to source')
call TDone('test_tree_elab')

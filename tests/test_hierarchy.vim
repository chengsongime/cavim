" Tree rows, instance paths, favourites, K and the trace name the instance the
" user looks at: below generate loops, after a rename, a change on disk, in a
" file with several modules, at a port name or a struct member.
execute 'source' fnameescape(expand('<sfile>:p:h') . '/lib.vim')
set nomore hidden columns=200 lines=60
call cavim#config_set({'favorites_dir': tempname(), 'test_selects': [], 'test_inputs': []})
let s:dir = TCopyFixture('hierarchy')
execute 'edit' fnameescape(s:dir . '/top.sv')
call TTrue(TWaitForServer(), 'server ready')
let s:uri = cavim#lsp#buffer_uri()
for s:i in range(100)
  let s:r = cavim#index#get(s:uri, [])
  if len(get(s:r, 'instances', [])) == 9 && s:r.complete | break | endif
  sleep 100m
endfor
call TEqual([len(s:r.instances), s:r.complete], [9, v:true], 'the project is indexed')

function! s:said() abort
  return execute('1messages')
endfunction
function! s:do(cmd, ...) abort
  let g:cavim.test_selects = copy(a:000)
  let g:cavim_last_select = []
  call setloclist(0, [], ' ', {'title': '', 'items': []})
  let @" = ''
  execute a:cmd
  return @"
endfunction
function! s:rows() abort
  return join(map(getloclist(0), 'v:val.text'), "\n")
endfunction
function! s:at(pat) abort
  call cursor(1, 1)
  call TTrue(search(a:pat, 'cW') > 0, 'found ' . a:pat)
endfunction
function! s:popup() abort
  let l:ids = popup_list()
  let l:t = empty(l:ids) ? [] : getbufline(winbufnr(l:ids[0]), 1, '$')
  call popup_clear()
  return l:t
endfunction
let s:top = win_getid()
let s:lanes = ['top.g_lane[0].u_leaf', 'top.g_lane[1].u_leaf']

" ---- a row of the source tree in a generate loop ------------------------------
RtlTree
let s:tree = bufnr('CavimRtlTree')
function! s:row(pat) abort
  call win_gotoid(bufwinid(s:tree))
  call s:at(a:pat)
endfunction
call s:row('(u_leaf)')
call TEqual(s:do('normal Y', 1), s:lanes[1], 'Y: the path with its generate block')
call TEqual(g:cavim_last_select, s:lanes, 'asked which one')
call TEqual(s:do('normal Y', -1), '', 'cancelled: nothing copied')
call s:do('CvWidth', 0)
call TEqual(get(s:popup(), 0, ''), s:lanes[0] . ' (leaf)', 'K on the row')
call s:do('CvWidth', -1)
call TEqual([s:popup(), s:said() =~# 'no instance selected$'], [[], 1], 'K cancelled')
call s:row('(u_plain)')
call TEqual([s:do('normal Y'), g:cavim_last_select], ['top.u_plain', []], 'a plain row is not asked about')
call s:row('(u_leaf)')
execute "normal \<CR>"
call TEqual(expand('%:t'), 'leaf.sv', 'jumped')
call TEqual(s:do('CvPath', 1), s:lanes[1], ':cvpath after the jump')
call TEqual(g:cavim_last_select, s:lanes, 'offers the instances of that row, not u_plain')
call s:at('y <= a')
call s:do('CvDriver')
call TEqual(g:cavim_last_select, [], 'asked once for this window')
call TMatch(s:rows(), 'top\.g_lane\[1\]\.u_leaf\.y\[7:0\] <- top\.g_lane\[1\]\.u_leaf\.a\[7:0\]', 'trace of that instance')
call TEqual(s:do('CvPath!', 2), 'top.u_plain', ':cvpath! asks again, about all of them')
call TEqual(g:cavim_last_select, s:lanes + ['top.u_plain'], 'all instances')
lclose
call s:row('(u_leaf)')
execute "normal \<CR>"
call s:at('y <= a')
let g:cavim.test_selects = [0]
call TEqual([cavim#wave#target('').instance, g:cavim_last_select], [s:lanes[0], s:lanes], 'a waveform too')

" ---- the remembered instance is gone: asked again ------------------------------
call s:do('CvPath!', 0)
let s:leafwin = win_getid()
split
execute 'edit' fnameescape(s:dir . '/top.sv')
let s:top = win_getid()
%s/\<u_leaf\>/u_lane/
call win_gotoid(s:leafwin)
call TEqual(s:do('CvPath', 1), 'top.g_lane[1].u_lane', 'after a rename')
call TEqual(g:cavim_last_select, ['top.g_lane[0].u_lane', 'top.g_lane[1].u_lane', 'top.u_plain'], 'the menu again')
call TEqual([s:do('CvPath'), g:cavim_last_select], ['top.g_lane[1].u_lane', []], 'and remembered')
call win_gotoid(s:top)
silent undo
call TFalse(match(getline(1, '$'), 'u_lane') >= 0, 'rename undone')

" ---- the cursor: generate signals, members, ports, modports --------------------
call s:at('lane_d = ')
call s:do('CvDriver', 1)
call TEqual(g:cavim_last_select, ['top.g_lane[0].lane_d', 'top.g_lane[1].lane_d'], 'a signal of a generate block')
call TMatch(s:rows(), 'top\.g_lane\[1\]\.lane_d\[7:0\] <- top\.req_q', 'its driver')
call s:at('req_q\.\zsdata;')
call s:do('CvDriver')
call TMatch(s:rows(), 'top\.req_q <- top\.d\[7:0\].*\[REG\]', 'a struct member')
call s:do('CvDriver req_q.data')
call TMatch(s:rows(), 'top\.req_q <- top\.d\[7:0\]', 'typed')
call s:do('CvDriver top.req_q.data[3]')
call TMatch(s:rows(), 'top\.req_q <- top\.d\[7:0\]', 'typed in full')
call s:at('\.\zsa(lane_d)')
call s:do('CvLoad', 0)
call TEqual(g:cavim_last_select, ['top.g_lane[0].u_leaf.a', 'top.g_lane[1].u_leaf.a'], 'a port name is the port, not top.a')
call TMatch(s:rows(), 'top\.g_lane\[0\]\.u_leaf\.a\[7:0\] -> top\.g_lane\[0\]\.u_leaf\.y', 'its loads')
call s:at('assign s')
call s:do('CvDriver')
call TEqual(getloclist(0), [], 'a keyword has no driver')
call TMatch(s:said(), "no signal 'assign' in top", 'and that is said')
call s:do('CvFav')
call TMatch(s:said(), "no signal 'assign' in top", 'nor is it a favourite')
call s:at('lane_d;')
call s:do('CvFav', 1)
call TMatch(s:said(), 'Favourite added: top.g_lane\[1\].lane_d$', 'favourite in a generate block')
call s:at('req_q\.\zsdata <=')
call s:do('CvFav')
call TMatch(s:said(), 'Favourite added: top.req_q.data$', 'favourite struct member')
call s:at('\.\zsgo(go)')
call s:do('CvFav')
call TMatch(s:said(), 'Favourite added: top.u_tx.go$', 'favourite port')
execute 'edit' fnameescape(s:dir . '/bus.sv')
call s:at('m\.\zsreq')
call s:do('CvFav')
call TMatch(s:said(), 'Favourite added: top.u_bus.req$', 'signal of the interface')
call s:do('CvDriver')
call TMatch(s:rows(), 'top\.u_bus\.req <- top\.u_tx\.go', 'its driver, through the modport')
call s:at('s\.\zsdat ')
call s:do('CvFav')
call s:do('CvFav')
call TMatch(s:said(), 'Favourite removed: top.u_bus.dat$', 'toggled')
lclose

" ---- the list: no error before a tree was open, jumps to those names -----------
call win_gotoid(bufwinid(s:tree))
close
let v:errmsg = ''
highlight clear CavimRtlTreeTitle
CvFavs
call TEqual(v:errmsg, '', 'the list opens without an error')
call TTrue(!empty(filter(getmatches(), 'v:val.group ==# "CavimRtlTreeTitle"')), 'with its title highlighted')
call TEqual(map(getline(3, '$'), 'matchstr(v:val, "\\S\\+")'),
      \ ['top.g_lane[1].lane_d', 'top.req_q.data', 'top.u_tx.go', 'top.u_bus.req'], 'the four')
for [s:n, s:want, s:inst] in [[3, ['top.sv', 'lane_d'], 'top'], [4, ['top.sv', 'data'], 'top'],
      \ [5, ['top.sv', 'go'], 'top'], [6, ['bus.sv', 'req'], 'top.u_tx']]
  call win_gotoid(bufwinid('CavimFavorites'))
  call cursor(s:n, 1)
  execute "normal \<CR>"
  call TEqual([expand('%:t'), expand('<cword>')], s:want, 'jump to favourite ' . s:n)
  call TEqual(s:do('CvPath'), s:inst, 'its instance ' . s:n)
endfor

" ---- a damaged list is kept ------------------------------------------------------
let s:store = glob(g:cavim.favorites_dir . '/*.json')
let s:cut = [readfile(s:store)[0][:-20]]
call writefile(s:cut, s:store)
execute 'edit' fnameescape(s:dir . '/top.sv')
call s:at('ram_q = ')
messages clear
call s:do('CvFav')
call TMatch(execute('messages'), 'cannot read .*json.*Kept as .*json\.bad', 'said where it is')
call TEqual(readfile(s:store . '.bad'), s:cut, 'the damaged file is kept')
call TEqual(map(cavim#fav#load(resolve(s:dir)), 'v:val.signal'), ['ram_q'], 'a new list')
call writefile(['3'], s:store)
call s:do('CvFav')
call TEqual([readfile(s:store . '.bad'), readfile(s:store . '.bad2')], [s:cut, ['3']], 'and another one')
call TEqual(glob(g:cavim.favorites_dir . '/*.json.[0-9]*', 0, 1), [], 'no temporary file left')
bwipeout CavimFavorites

" ---- several modules in a file, an interface, a package --------------------------
execute 'edit' fnameescape(s:dir . '/multi.sv')
call cavim#lsp#wait_parsed(bufnr('%'))
for [s:pat, s:want] in [['y = x;', 'top.u_first'], ['keep_hier', 'top.u_first'], ['y = x; endmodule module', 'top.u_second'],
      \ ['third (', 'top.u_third'], ['y = \~x', 'top.u_third']]
  call s:at(s:pat)
  call TEqual(s:do('CvPath'), s:want, 'module at: ' . s:pat)
endfor
for [s:file, s:pat] in [['multi.sv', 'localparam'], ['multi.sv', '^$'], ['bus.sv', 'logic  *req']]
  execute 'edit' fnameescape(s:dir . '/' . s:file)
  call s:at(s:pat)
  call TEqual(s:do('CvPath'), '', 'no module at: ' . s:pat)
  call TMatch(s:said(), 'the cursor is not inside a module', 'said at: ' . s:pat)
endfor
call cavim#instpath#signal('')
call TMatch(s:said(), '\[Cavim\] the cursor is not inside a module', 'said without :cvpath by the other commands')

" A buffer the server does not have: from the text.
new
call setline(1, readfile(s:dir . '/multi.sv'))
for [s:pat, s:want] in [['older (', ''], ['y = x;', 'first'], ['localparam', '']]
  call s:at(s:pat)
  call TEqual(cavim#instpath#cursor_module(), s:want, 'without the server: ' . s:pat)
endfor
bwipeout!

" ---- K: strings, interface ports, shorthand --------------------------------------
execute 'edit' fnameescape(s:dir . '/top.sv')
CvWidth top.g_lane[0].u_leaf
let s:t = join(s:popup(), "\n")
call TMatch(s:t, 'NAME: default "leaf" -> override "lane" -> "lane"', 'a string parameter')
call TMatch(s:t, 'input *clk  logic *1 bit *| clk *1 bit\n', 'the actual of `.clk`')
CvWidth top.u_rx
call TMatch(join(s:popup(), "\n"), 'interface s  bus_if.snk  |  u_bus', 'an interface port')
call s:at('\.\zss(u_bus)')
CvWidth
call TMatch(s:popup()[1], '^interface s ', 'first when the cursor is on it')

" ---- the trace says what is wrong, also from the tree -----------------------------
CvDriver tpo.q
call TMatch(s:said(), "Trace: no top module 'tpo' in this project", 'mistyped top')
RtlTree
let s:source = win_getid()
call win_gotoid(bufwinid(s:tree))
let s:here = win_getid()
CvDriver top.q
call TEqual(win_getid(), s:here, 'still in the tree')
call TMatch(join(map(getloclist(s:source), 'v:val.text')), 'top\.q\[7:0\] <- top\.u_rx\.q', 'the list belongs to the source window')
call win_gotoid(s:source)
lclose
" Listed in two projects: neither is the one that is meant.
call mkdir(s:dir . '/other')
call writefile(['[design]', 'vcode = "other.f"'], s:dir . '/other/lazyverilog.toml')
call writefile(['../top.sv', 'own.sv'], s:dir . '/other/other.f')
call writefile(['module own (input logic a, output logic b); assign b = a; endmodule'], s:dir . '/other/own.sv')
let s:both = win_getid()
execute 'split' fnameescape(s:dir . '/other/own.sv')
call cavim#lsp#wait_parsed(bufnr('%'))
call win_gotoid(s:both)
CvDriver top.q
call TMatch(s:said(), 'no elaborated design for top.q: this file belongs to several projects', 'a file of two projects')
execute 'bwipeout' bufnr('other/own.sv')
call delete(s:dir . '/other/lazyverilog.toml')
CvRescan
CvDriver top.q
call TMatch(s:rows(), 'top\.q\[7:0\] <- top\.u_rx\.q', 'and of one again')
lclose

" ---- a module without source -------------------------------------------------------
call setline(search('assign ram_q = a;'), '  VENDOR_RAM u_ram (.CLK(clk), .A(a), .Q(ram_q));')
call s:do('CvDriver top.ram_q')
call TMatch(s:rows(), 'top\.ram_q\[7:0\] <- top\.u_ram\.Q  module VENDOR_RAM not found \[candidate\]', 'named as the driver')
call TMatch(getloclist(0, {'title': 1}).title, '\[partial\]', 'partial')
call TMatch(s:said(), 'incomplete elaboration (a missing module or an error)', 'and why')
call s:row('(u_leaf)')
call TEqual([s:do('normal Y', 0), g:cavim_last_select], [s:lanes[0], s:lanes], 'the tree rows still resolve')
call win_gotoid(s:source)
silent undo
lclose

" ---- a file that is not open changes on disk ---------------------------------------
execute 'edit' fnameescape(s:dir . '/leaf.sv')
let s:mid = 'module mid (input logic x, output logic y);'
call writefile([s:mid, '  deep u_f (.x(x), .y(y));', 'endmodule', 'module mtop (input logic x, output logic y);',
      \ '  mid u_mid (.x(x), .y(y));', 'endmodule'], s:dir . '/mid.sv')
call writefile(['module deep (input logic x, output logic y);', '  assign y = x;', 'endmodule'], s:dir . '/deep.sv')
call writefile(['mid.sv', 'deep.sv'], s:dir . '/design.f', 'a')
execute 'edit' fnameescape(s:dir . '/deep.sv')
RtlTreeReverse
call win_gotoid(bufwinid(s:tree))
normal r
call TTrue(search('^.*mid (u_f)') > 0, 'r: a file added to the filelist')
call win_gotoid(s:source)
call TEqual(s:do('CvPath!', 0), 'mtop.u_mid.u_f', 'also in :cvpath')
unlet! w:cavim_inst_path
call system('sed -i "s/u_f /u_g /" ' . shellescape(s:dir . '/mid.sv'))
call win_gotoid(bufwinid(s:tree))
normal r
call TTrue(search('^.*mid (u_g)') > 0, 'r: the changed file')
call win_gotoid(s:source)
call TEqual(s:do('CvPath', 0), 'mtop.u_mid.u_g', ':cvpath: not the one asked before')
call system('sed -i "s/u_g /u_h /" ' . shellescape(s:dir . '/mid.sv'))
CvRescan
call TEqual(s:do('CvPath', 0), 'mtop.u_mid.u_h', ':cvrescan too')
call system('sed -i "s/u_h /u_i /" ' . shellescape(s:dir . '/mid.sv'))
doautocmd FocusGained
for s:i in range(100)
  if s:do('CvPath', 0) ==# 'mtop.u_mid.u_i' | break | endif
  sleep 50m
endfor
call TEqual(@", 'mtop.u_mid.u_i', 'back from another program: by itself')
call win_gotoid(bufwinid(s:tree))
close

" ---- 'nohidden' with unsaved changes: one more window, not one per jump -------------
only
set nohidden
execute 'edit!' fnameescape(s:dir . '/top.sv')
call setline(1, getline(1) . ' ')
RtlTreeElab
for s:pat in ['u_bus', 'u_tx', 'g_lane\[0\]', 'u_first']
  call s:row(s:pat)
  execute "normal \<CR>"
endfor
call TEqual(map(range(1, winnr('$')), 'fnamemodify(bufname(winbufnr(v:val)), ":t")'),
      \ ['multi.sv', 'top.sv', 'CavimRtlTree'], 'the split is used again')
execute 'edit!'
call TDone('test_hierarchy')

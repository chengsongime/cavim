" What the group commands say of interface ports and of types they
" do not write.  An export writes the struct.  Two ends on one interface instance are connected; two equal
" types are no conflict; several packed dimensions are written as numbers.
execute 'source' fnameescape(expand('<sfile>:p:h') . '/lib.vim')
set nomore hidden noswapfile
let s:dir = TCopyFixture('group_types')
execute 'edit' fnameescape(s:dir . '/top.sv')
call TTrue(TWaitForServer(), 'server ready')
let s:before = getline(1, '$')

function! s:report(args) abort
  execute 'CvCheckGroup' a:args
  let l:text = join(getline(1, '$'), "\n")
  if bufname('%') ==# 'CavimCheckGroup'
    normal q
  endif
  return l:text
endfunction

call TMatch(s:report('U_SRC.bus U_DST.bus'), 'if  interface BUS\.master .* / interface BUS\.slave (0)  connected by link', 'one interface instance')
call TMatch(s:report('U_SRC.bus U_TWIN.bus'), 'connected by link', 'with the modport named')
call TMatch(s:report('U_SRC.bus U_FAR.bus'), 'interface port, not checked: connected to link/other', 'two interface instances')
call TMatch(s:report('U_DST.bus U_TWIN.bus'), 'interface link: both ends are BUS\.slave', 'the same modport twice')
let s:vec = s:report('U_SRC.vec U_DST.vec')
call TMatch(s:vec, 'pair .*type not supported, only logic and reg vectors: ', 'struct')
call TTrue(s:vec !~# 'conflict', 'equal types are no conflict')

function! s:run(command, confirms, selects) abort
  call cavim#config_set({'test_confirms': copy(a:confirms), 'test_selects': copy(a:selects)})
  let g:cavim_last_confirm_preview = []
  messages clear
  execute a:command
  return join(g:cavim_last_confirm_preview, "\n")
endfunction

let s:preview = s:run('ConnectGroup U_SRC.bus U_DST.bus link', [1], [])
call TMatch(s:preview, '\[ \] .*\[connected\]', 'connected interface is not selected')
call TEqual(getline(1, '$'), s:before, 'and nothing is written for it')

" fields: data, pair, valid; two instances: the struct is left out.
let s:preview = s:run('ConnectGroup U_SRC.vec U_DST.vec vv', [2, 1], [1, 0])
call TMatch(s:preview, 'fixed width (several packed dimensions): data', 'numbers are said')
call TEqual(getline(1, 8), [
      \ 'module TOP;',
      \ '    wire [1:0][7:0] vv_data;',
      \ '    wire vv_valid;',
      \ '',
      \ '    BUS link ();',
      \ '    BUS other ();',
      \ '    SRC U_SRC (.bus_if (link), .vec_data (vv_data), .vec_valid (vv_valid));',
      \ '    DST U_DST (.bus_if (link), .vec_data (vv_data), .vec_valid (vv_valid));'], 'same level') " first lines
call s:run('ConnectUndo', [1], [])
call s:run('ExportGroup U_SRC.vec xx', [2, 1], [1, 0])
call TEqual(getline(1, 5), ['module TOP (', '    output wire [1:0][7:0] xx_data,', '    output pk::pair_t xx_pair,', '    output wire xx_valid', ');'], 'export')
silent write
" iverilog does not read an interface port list.
for s:tool in filter(['slang', 'verilator'], 'executable(v:val)')[:0]
  call system('cd ' . shellescape(s:dir) . ' && ' . {'slang': 'slang --top TOP', 'verilator': 'verilator --lint-only -Wno-fatal --top-module TOP'}[s:tool] . ' leaf.sv top.sv')
  call TEqual(v:shell_error, 0, 'export: compiles with ' . s:tool)
endfor
call s:run('ConnectUndo', [1], [])
call TEqual(getline(1, '$'), s:before, 'undone')
call TDone('test_group_types')

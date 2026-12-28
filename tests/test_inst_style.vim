" :CvInst in a project that is not written in the house style: the name its lint
" allows, the indent of the place, blank lines around, `.clk_i,` where the module
" has it, and <Tab> through the parameters, too.
execute 'source' fnameescape(expand('<sfile>:p:h') . '/lib.vim')
set nomore hidden noswapfile expandtab shiftwidth=8
let s:dir = TCopyFixture('inst_style')
execute 'edit' fnameescape(s:dir . '/top.sv')
call TTrue(TWaitForServer(), 'server ready')
for s:i in range(100)
  if index(cavim#inst#modules(), 'sync') >= 0
    break
  endif
  sleep 100m
endfor
let s:before = getline(1, '$')
let s:params = ' #(.STAGES( 2 ), .INIT( 1''b0 )) '

" The new lines and a line around them, after :CvInst on the line that a:1 gives.
function! s:inst(module, offset, args) abort
  call cursor(search('\C^module ' . a:module, 'nw'), 1)
  call cursor(line('.') + a:offset, 1)
  execute 'CvInst' a:args
  call writefile(getline(1, '$'), s:dir . '/new')
  let l:diff = systemlist('diff -U1 ' . shellescape(s:dir . '/top.sv') . ' ' . shellescape(s:dir . '/new'))[3:]
  let l:at = [line('.') - search('\C^module ' . a:module, 'nw'), expand('<cword>')]
  silent undo
  call TEqual(getline(1, '$'), s:before, a:module . ' ' . a:offset . ': one undo')
  return [l:diff, l:at]
endfunction

let s:ports = ['.clk_i( clk_i ),', '.serial_i( serial_i ),', '.serial_o( serial_o )']
let s:short = ['.clk_i,'] + s:ports[1:]
function! s:new(indent, name, ports) abort
  return ['+' . a:indent . 'sync' . s:params . a:name . '('] + map(copy(a:ports), '"+" . a:indent . "  " . v:val') + ['+' . a:indent . ');']
endfunction

call TEqual(s:inst('fresh', 3, 'sync'), [[' '] + s:new('  ', 'i_sync', s:ports) + ['+', ' endmodule'], [4, 'i_sync']], 'below a header: one level, the name of the project')
call TEqual(s:inst('fresh', 4, 'sync i_x'), [[' '] + s:new('  ', 'i_x', s:ports) + ['+', ' endmodule'], [4, 'i_x']], 'on endmodule: in front of it')
call TEqual(s:inst('body', 5, 'sync'), [[' '] + s:new('  ', 'i_sync', s:short) + ['+', '   logic a, b;'], [6, 'i_sync']], 'below a header with a body: like the body, .clk_i as it is written there')
call TEqual(s:inst('body', 7, 'sync'), [[' '] + s:new('  ', 'i_sync', s:short) + ['+', '   // the first one'], [8, 'i_sync']], 'the only blank line between two blocks')
call TEqual(s:inst('body', 15, 'sync'), [['   for (genvar i = 0; i < N; i++) begin : gen_bits // each', '-'] + s:new('    ', 'i_sync', s:short) + ['   end'], [15, 'i_sync']], 'in an empty block: one deeper, no blank lines')
call TEqual(s:inst('body', 17, 'sync'), [['   for (genvar i = 0; i < N; i++) begin'] + s:new('      ', 'i_sync', s:short) + ['       logic c;'], [18, 'i_sync']], 'at the top of a block: like what is there')

" ── the default name ─────────────────────────────────────────────────────
function! s:name(pattern) abort
  call writefile(['[lint.naming]', 'instance_pattern = ' . a:pattern], s:dir . '/lazyverilog.toml')
  return cavim#inst#default_name('sync')
endfunction
call TEqual(s:name('"^(u|dut)_\\w+$"'), 'u_sync', 'u_ where i_ does not fit')
call TEqual(s:name('''^U_[A-Z0-9_]+$'''), 'U_SYNC', 'the house name fits')
call TEqual(s:name('"^(?:[a-z]+)_x=?$"'), 'U_SYNC', 'nothing fits: the house name')
call TEqual(s:name('"^i_(?!sync)"'), 'U_SYNC', 'a pattern that Vim has no word for')
call writefile(['[lint.naming]', 'module_pattern = "^i_"', '#instance_pattern = "^i_"'], s:dir . '/lazyverilog.toml')
call TEqual(cavim#inst#default_name('sync'), 'U_SYNC', 'no pattern')
call s:name('"^i_"')
let g:cavim.inst_name = 'X_{module}'
call TEqual(cavim#inst#default_name('sync'), 'X_sync', 'the option of the user wins')
call TDone('test_inst_style')

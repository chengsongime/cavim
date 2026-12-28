" New ports and connections are written like the ones beside them: the kind of
" the port, the indent, the blanks inside ( net ), and behind the last one.
execute 'source' fnameescape(expand('<sfile>:p:h') . '/lib.vim')
set nomore hidden noswapfile
let s:dir = TCopyFixture('group_style')
execute 'edit' fnameescape(s:dir . '/top.sv')
call TTrue(TWaitForServer(), 'server ready')
let s:before = getline(1, '$')

" The changed lines of the text, `-` old and `+` new, after command in module.
function! s:run(module, command, tag) abort
  call cursor(search('^module ' . a:module . '\>', 'nw'), 1)
  call cavim#config_set({'test_confirms': [1], 'test_selects': []})
  execute a:command
  call writefile(s:before, s:dir . '/old')
  call writefile(getline(1, '$'), s:dir . '/new.sv')
  let l:diff = filter(systemlist('diff -U0 ' . shellescape(s:dir . '/old') . ' ' . shellescape(s:dir . '/new.sv')), 'v:val =~# "^[-+] \\|^[-+]$"')
  if executable('iverilog')
    call TEqual(systemlist('iverilog -g2012 -o /dev/null ' . shellescape(s:dir . '/new.sv')), [], a:tag . ': compiles')
  endif
  call cavim#config_set({'test_confirms': [1]})
  CvUndo
  call TEqual(getline(1, '$'), s:before, a:tag . ': undone')
  return l:diff
endfunction

call TEqual(s:run('soc', 'CvConnectGroup i_left.i_gen.tick i_right.i_use.use tick', 'route'), [
      \ '-  output logic busy_o',
      \ '+  output logic busy_o,',
      \ '+  output logic [3:0] tick_cnt_o,',
      \ '+  output logic tick_on_o',
      \ '-    .tick_cnt_o (  ), // the count',
      \ '-    .tick_on_o  ()',
      \ '+    .tick_cnt_o ( tick_cnt_o ), // the count',
      \ '+    .tick_on_o  (tick_on_o)',
      \ '-  output logic idle_o',
      \ '+  output logic idle_o,',
      \ '+  input  wire [3:0] tick_cnt_i,',
      \ '+  input  wire  tick_on_i',
      \ '-    .clk_i      ( clk_i ) // no comma behind it',
      \ '+    .clk_i      ( clk_i ), // no comma behind it',
      \ '+    .use_cnt_i  ( tick_cnt_i ),',
      \ '+    .use_on_i   ( tick_on_i )',
      \ '+  wire [3:0] tick_cnt;',
      \ '+  wire tick_on;',
      \ '+',
      \ '-    .busy_o ( busy )',
      \ '+    .busy_o ( busy ),',
      \ '+    .tick_cnt_o ( tick_cnt ),',
      \ '+    .tick_on_o ( tick_on )',
      \ '-    .idle_o ( idle  ) /* idle */',
      \ '+    .idle_o ( idle  ), /* idle */',
      \ '+    .tick_cnt_i ( tick_cnt ),',
      \ '+    .tick_on_i ( tick_on )'], 'route: like the lines beside them; an input stays a wire below `default_nettype none')
call TEqual(s:run('old_unit', 'CvConnectExport i_gen.tick tick', 'other kinds'), [
      \ '-  output reg  seen_o',
      \ '+  output reg  seen_o,',
      \ '+  output wire [3:0] tick_cnt_o,',
      \ '+  output wire tick_on_o',
      \ '-  tick_gen i_gen (.clk_i(clk_i), .tick_cnt_o(), .tick_on_o());',
      \ '+  tick_gen i_gen (.clk_i(clk_i), .tick_cnt_o(tick_cnt_o), .tick_on_o(tick_on_o));'], 'no logic beside it: wire, no blanks')
call TDone('test_group_style')

" Like test_group_branch, with the macro of the first branches on: the list opens in
" the first branch, and once more in the text of the other one.
execute 'source' fnameescape(expand('<sfile>:p:h') . '/lib.vim')
set nomore hidden noswapfile
let s:dir = TCopyFixture('group_branch')
call writefile(['+define+NET'] + readfile(s:dir . '/design.f'), s:dir . '/design.f')
" An include guard, whose `endif is not the one of a head.
call writefile(['`ifndef TOP_SV', '`define TOP_SV'] + readfile(s:dir . '/top.sv') + ['`endif'], s:dir . '/top.sv')
execute 'edit' fnameescape(s:dir . '/top.sv')
call TTrue(TWaitForServer(), 'server ready')
let s:before = getline(1, '$')

function! s:run(module, command) abort
  call cursor(search('^module ' . a:module . '\>', 'nbw'), 1)
  call search('^  \h\w* .*(')
  call cavim#config_set({'test_confirms': [2, 1], 'test_selects': [1, 0]})
  let g:cavim_last_confirm_preview = []
  execute a:command
  return join(g:cavim_last_confirm_preview, "\n")
endfunction

let s:preview = s:run('region_head', 'CvConnectGroup u_src.m u_dst.s lk')
call TEqual(getline(1, '$'), s:before, 'region_head: nothing is written')
call TEqual(len(split(s:preview, '\V[u_src has no connection outside `ifdef or translate_off, connect one there first]', 1)), 4, 'region_head: each field with the reason')

call s:run('head', 'CvConnectGroup u_src.m u_dst.s lk')
let s:at = index(getline(1, '$'), '  ) u_src (', search('^module head\>', 'nw'))
call TEqual(getline(s:at + 1, s:at + 8), ['  ) u_src (', '  `endif', '`ifdef CNT', '    .m_any_o ( lk_any ),', '`endif',
      \ '    .m_data_o ( lk_data ),', '    .m_valid_o ( lk_valid ),', '    .clk_i ( clk_i ),'], 'head: behind the `endif')
call TEqual(getline(line('$') - 10, '$'), s:before[-11:], 'head: nothing at the end of the file')
call TEqual(line('$'), len(s:before) + 15, 'head: three wires, connections and `ifdefs')
call TDone('test_group_branch_on')

" An `ifdef or a translate_off around the head, the list or the empty connections
" of an instance: what :CvConnectGroup and :CvConnectExport write is there in every
" configuration and for synthesis, or the field is refused with the reason.  Test
" group_branch_on has the other branches of the heads active.
execute 'source' fnameescape(expand('<sfile>:p:h') . '/lib.vim')
set nomore hidden noswapfile
let s:dir = TCopyFixture('group_branch')
execute 'edit' fnameescape(s:dir . '/top.sv')
call TTrue(TWaitForServer(), 'server ready')
let s:before = getline(1, '$')

" The errors of iverilog for top in each configuration, and for the text without its
" translate_off regions, as synthesis reads it.
function! s:errors(top) abort
  if !executable('iverilog')
    return []
  endif
  let l:cut = []
  let l:off = 0
  for l:line in getline(1, '$')
    let l:off = l:line =~# 'translate_off' || l:off && l:line !~# 'translate_on'
    call add(l:cut, l:off ? '' : l:line)
  endfor
  let l:out = []
  for [l:name, l:lines] in [['all.sv', getline(1, '$')], ['cut.sv', l:cut]]
    call writefile(l:lines, s:dir . '/' . l:name)
    " (Two modules are only there with CNT.)
    for l:d in a:top =~# '^whole_' ? ['-DCNT ', '-DCNT -DNET '] : ['', '-DCNT ', '-DNET ', '-DCNT -DNET ']
      let l:said = systemlist('cd ' . shellescape(s:dir) . ' && iverilog -g2012 -Wall ' . l:d . '-s ' . a:top . ' -o /dev/null pkg.sv kids.sv ' . l:name)
      let l:out += map(filter(l:said, 'v:val =~# "error\\|implicit\\|expects"'), 'l:d . v:val')
    endfor
  endfor
  return l:out
endfunction
if !executable('iverilog')
  call TNote('compile checks SKIPPED (no iverilog)')
endif

" Runs command in module, chooses the safe fields and applies them.  Leaves the
" preview in s:preview, the messages in s:said; gives the changed lines.
function! s:run(module, command, top) abort
  call cursor(search('^module ' . a:module . '\>', 'nbw'), 1)
  call search('^  \h\w* .*(')
  call cavim#config_set({'test_confirms': [2, 1], 'test_selects': [1, 0]})
  let g:cavim_last_confirm_preview = []
  messages clear
  execute a:command
  let [s:preview, s:said] = [join(g:cavim_last_confirm_preview, "\n"), execute('messages')]
  if getline(1, '$') ==# s:before
    return []
  endif
  call TEqual(s:errors(a:top), [], a:module . ': compiles in every configuration')
  call writefile(s:before, s:dir . '/old')
  call writefile(getline(1, '$'), s:dir . '/new')
  let l:diff = systemlist('diff -U1 ' . shellescape(s:dir . '/old') . ' ' . shellescape(s:dir . '/new'))
  call cavim#config_set({'test_confirms': [1]})
  CvUndo
  call TEqual(getline(1, '$'), s:before, a:module . ': undone')
  return filter(l:diff[2:], 'v:val !~# "^@@"')
endfunction

function! s:safe() abort
  return filter(split(s:preview, "\n"), 'v:val =~# "^\\[x\\]"')
endfunction

for s:top in ['head', 'branches', 'comma', 'whole', 'region', 'taken', 'taken_mid', 'region_head', 'whole_module', 'whole_route', 'route', 'region_route', 'sim_route', 'bare_mid']
  call TEqual(s:errors(s:top), [], s:top . ': the fixture compiles')
endfor

" ── an empty connection outside of the `ifdef of its port ─────────────────
let s:diff = s:run('open_pins', 'CvConnectGroup u_src.m u_dst.s lk', 'src')
call TMatch(s:preview, 'm_any_o -> .*\[u_dst\.s_any_i() stands outside `ifdef CNT, delete it first\]', 'open: the reason')
call TMatch(s:preview, "\nu_dst\\.s_any_i() stands outside `ifdef CNT, delete it first\n", 'open: the reason where it is not cut off')
call TEqual(len(s:safe()), 2, 'open: the others are safe')
call TEqual(filter(copy(s:diff), 'v:val =~# "^[-+]"'), [
      \ '-  src u_src (.clk_i (clk_i));',
      \ '+  wire [3:0] lk_data;',
      \ '+  wire lk_valid;',
      \ '+',
      \ '+  src u_src (.clk_i (clk_i), .m_data_o (lk_data), .m_valid_o (lk_valid));',
      \ '-    .s_valid_i ( ),',
      \ '-    .s_data_i  ()',
      \ '+    .s_valid_i (lk_valid),',
      \ '+    .s_data_i  (lk_data)'], 'open: only the safe ones are written')
let s:diff = s:run('route_open', 'CvConnectGroup u_mid.u_src.m u_open.s lk', 'src')
call TMatch(s:preview, 'm_any_o -> .*\[u_open\.s_any_i() stands outside `ifdef CNT, delete it first\]', 'open, route: the reason')
call TTrue(!empty(s:diff) && match(s:diff, 'lk_any') < 0, 'open, route: only the safe ones are written')
" Inside the same `ifdef with its whole instance it stays right.
let s:diff = s:run('whole', 'CvConnectGroup u_src.m u_dst.s lk', 'whole')
call TEqual(len(s:safe()), 3, 'whole instance inside: safe')
call TTrue(index(s:diff, '+    .s_any_i (lk_any),') >= 0, 'whole instance inside: written')
" And with its whole module.
let s:diff = s:run('whole_module', 'CvConnectGroup u_src.m u_dst.s lk', 'whole_module')
call TEqual(len(s:safe()), 3, 'whole module inside: safe')
call TTrue(match(s:diff, '^+  dst u_dst (.*\.s_any_i (lk_any)') >= 0, 'whole module inside: written')
let s:diff = s:run('whole_route', 'CvConnectGroup u_mid.u_src.m u_dst.s lk', 'whole_route')
call TEqual(len(s:safe()), 3, 'whole modules inside, route: safe')
call TTrue(match(s:diff, '^+  src u_src (.*\.m_any_o (lk_any_o)') >= 0, 'whole modules inside, route: written')

" ── the time unit of the module ───────────────────────────────────────────
let s:diff = s:run('units', 'CvConnectGroup u_src.m u_dst.s lk', 'units')
call TEqual(s:diff[: 2], ['   import tb_pkg::*;', '+  wire [3:0] lk_data;', '+  wire lk_valid;'], 'timeunit: the wires below it')

" ── the head of the instance in the branches ──────────────────────────────
call TEqual(s:run('head', 'CvConnectGroup u_src.m u_dst.s lk', 'head'), [
      \ '          sim_pkg::S;  // sizes',
      \ '+  wire [3:0] lk_data;',
      \ '+  wire lk_valid;',
      \ '+`ifdef CNT',
      \ '+  wire lk_any;',
      \ '+`endif',
      \ ' ',
      \ '   `endif',
      \ '+`ifdef CNT',
      \ '+    .m_any_o ( lk_any ),',
      \ '+`endif',
      \ '+    .m_data_o ( lk_data ),',
      \ '+    .m_valid_o ( lk_valid ),',
      \ '     .clk_i ( clk_i ),',
      \ '   dst u_dst (',
      \ '+`ifdef CNT',
      \ '+    .s_any_i ( lk_any ),',
      \ '+`endif',
      \ '+    .s_data_i ( lk_data ),',
      \ '+    .s_valid_i ( lk_valid ),',
      \ '     .clk_i ( clk_i )'], 'head: behind the `endif, the wires below the imports')
let s:mid = [
      \ ' `endif',
      \ '+`ifdef CNT',
      \ '+    output logic lk_any_o,',
      \ '+`endif',
      \ '+    output logic [3:0] lk_data_o,',
      \ '+    output logic lk_valid_o,',
      \ '   input logic clk_i',
      \ '   `endif',
      \ '+`ifdef CNT',
      \ '+    .m_any_o (lk_any_o),',
      \ '+`endif',
      \ '+    .m_data_o (lk_data_o),',
      \ '+    .m_valid_o (lk_valid_o),',
      \ '     .clk_i (clk_i)']
call TEqual(s:run('mid', 'CvConnectExport u_src.m lk', 'route'), s:mid, 'export: ports and connections behind the `endif')
let s:diff = s:run('route', 'CvConnectGroup u_mid.u_src.m u_dst.s lk', 'route')
call TEqual(s:diff[: len(s:mid) - 1], s:mid, 'route: the same in the module between')
call TEqual(s:diff[len(s:mid) : len(s:mid) + 14], [
      \ '   import tb_pkg::*;',
      \ '+  wire [3:0] lk_data;',
      \ '+  wire lk_valid;',
      \ '+`ifdef CNT',
      \ '+  wire lk_any;',
      \ '+`endif',
      \ '+',
      \ '   `ifdef NET',
      \ '   `endif',
      \ '+`ifdef CNT',
      \ '+    .lk_any_o (lk_any),',
      \ '+`endif',
      \ '+    .lk_data_o (lk_data),',
      \ '+    .lk_valid_o (lk_valid),',
      \ '     .clk_i (clk_i)'], 'route: and in the common parent')

" The other branch connects .m_valid_o: a second one behind the `endif is wrong there.
for [s:module, s:command] in [['taken', 'CvConnectGroup u_src.m u_dst.s lk'], ['taken_mid', 'CvConnectExport u_src.m lk']]
  let s:diff = s:run(s:module, s:command, s:module)
  call TMatch(s:preview, 'm_valid_o -> .*\[\.m_valid_o is connected in another `ifdef configuration\]', s:module . ': the reason')
  call TEqual(len(s:safe()), 2, s:module . ': the others are safe')
  call TTrue(!empty(s:diff) && match(s:diff, 'lk_valid') < 0, s:module . ': only those are written')
endfor

" ── no place that is right ────────────────────────────────────────────────
let s:all = 'has no connection outside `ifdef or translate_off, connect one there first'
for [s:module, s:command, s:why] in [
      \ ['branches', 'CvConnectGroup u_src.m u_dst.s lk', 'u_src ' . s:all],
      \ ['comma', 'CvConnectGroup u_src.m u_dst.s lk', 'u_src goes on with a comma behind `endif, write the new connection by hand'],
      \ ['region_head', 'CvConnectGroup u_src.m u_dst.s lk', 'u_src ' . s:all],
      \ ['region', 'CvConnectGroup u_src.m u_dst.s lk', 'u_dst ' . s:all],
      \ ['route', 'CvConnectGroup u_region.u_src.m u_dst.s lk', 'u_src ' . s:all],
      \ ['region_mid', 'CvConnectExport u_src.m lk', 'u_src ' . s:all]]
  call TEqual(s:run(s:module, s:command, 'src'), [], s:module . ': nothing is written')
  call TEqual(s:safe(), [], s:module . ': no field is safe')
  call TEqual(len(split(s:preview, '\V[' . s:why . ']', 1)), 4, s:module . ': each field with the reason')
endfor
for [s:module, s:command, s:why] in [
      \ ['region_route', 'CvConnectGroup u_mid.u_src.m u_dst.s lk', 'region_route.u_mid ' . s:all],
      \ ['sim_route', 'CvConnectGroup u_sim.u_src.m u_dst.s lk', 'sim_mid has no port outside `ifdef or translate_off, declare one there first'],
      \ ['sim_mid', 'CvConnectExport u_src.m lk', 'sim_mid has no port outside `ifdef or translate_off, declare one there first'],
      \ ['bare_mid', 'CvConnectExport u_src.m lk', 'bare_mid has no port list and its header stands inside `ifdef, write the list first']]
  call TEqual(s:run(s:module, s:command, 'src'), [], s:module . ': nothing is written')
  call TMatch(s:said, '\V: ' . s:why, s:module . ': the reason')
endfor
call TEqual(readfile(s:dir . '/top.sv'), s:before, 'the file is as it was')
call TDone('test_group_branch')

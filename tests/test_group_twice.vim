" An instance or a module header that is complete in more than one branch of an `ifdef,
" and a port that more than one branch connects: :CvConnectGroup and :CvConnectExport
" reach the active branch only, so the field is refused with the reason, or what is
" written is right in every configuration.  Test group_other_macro has the macro on.
execute 'source' fnameescape(expand('<sfile>:p:h') . '/lib.vim')
set nomore hidden noswapfile
let s:macro = get(g:, 'twice_macro', '')
let s:dir = TCopyFixture('group_twice')
call writefile((empty(s:macro) ? [] : ['+define+' . s:macro]) + readfile(s:dir . '/design.f'), s:dir . '/design.f')
execute 'edit' fnameescape(s:dir . '/top.sv')
call TTrue(TWaitForServer(), 'server ready')
let s:before = getline(1, '$')

" What the compiler says about ports in each configuration, and its errors.
function! s:lint() abort
  let l:out = {'errors': [], 'ports': {}}
  call writefile(getline(1, '$'), s:dir . '/now.sv')
  for l:d in ['', '+define+A', '+define+B', '+define+A+B']
    call writefile((empty(l:d) ? [] : [l:d]) + ['kids.sv', 'now.sv'], s:dir . '/lint.f')
    let l:said = systemlist('cd ' . shellescape(s:dir) . ' && lazyverilog-lint --compile-only -f lint.f 2>&1')
    let l:out.errors += map(filter(copy(l:said), 'v:val =~# "error\\|implicit\\|multiple"'), 'l:d . " " . v:val')
    let l:out.ports[l:d] = len(filter(l:said, 'v:val =~# "has no connection"'))
  endfor
  return l:out
endfunction
if executable('lazyverilog-lint')
  let s:lint = s:lint()
  call TEqual(s:lint.errors, [], 'the fixture compiles')
else
  call TNote('compile checks SKIPPED (no lazyverilog-lint)')
endif

" Runs command in module, chooses the safe fields and applies them.  Leaves the preview
" in s:preview and the messages in s:said; gives the lines it added or took away.
function! s:run(module, ...) abort
  " (A module that stands in each branch: the first one with the macro, else the last.)
  call cursor(empty(s:macro) ? 1 : line('$'), 1)
  call cursor(search('^module ' . a:module . '\>', empty(s:macro) ? 'nbw' : 'nw'), 1)
  call search('^  \h\w* .*(')
  call cavim#config_set({'test_confirms': [2, 1], 'test_selects': [1, 0]})
  let g:cavim_last_confirm_preview = []
  messages clear
  execute a:0 ? a:1 : 'CvConnectGroup u_src.m u_dst.s lk'
  let [s:preview, s:said] = [join(g:cavim_last_confirm_preview, "\n"), execute('messages')]
  if getline(1, '$') ==# s:before
    return []
  endif
  if executable('lazyverilog-lint')
    let s:now = s:lint()
    call TEqual(s:now.errors, [], a:module . ': compiles in every configuration')
    let l:new = map(copy(s:lint.ports), 'v:val - s:now.ports[v:key]')
    if a:module !=# 'p_mod_else'
      " (That one has another module in each configuration.  A field that says so has no net with A.)
      let l:less = s:preview =~# '\<s_valid_i is driven only inside `ifndef A\n'
      call TEqual(l:new, {'': l:new[''], '+define+B': l:new[''], '+define+A': l:new[''] - l:less, '+define+A+B': l:new[''] - l:less}, a:module . ': every configuration has the connections')
    endif
  endif
  call writefile(s:before, s:dir . '/old')
  call writefile(getline(1, '$'), s:dir . '/new')
  let l:diff = systemlist('diff -U0 ' . shellescape(s:dir . '/old') . ' ' . shellescape(s:dir . '/new'))
  call cavim#config_set({'test_confirms': [1]})
  CvUndo
  call TEqual(getline(1, '$'), s:before, a:module . ': undone')
  return filter(l:diff[2:], 'v:val !~# "^@@"')
endfunction

function! s:safe() abort
  return filter(split(s:preview, "\n"), 'v:val =~# "^\\[x\\]"')
endfunction

" The safe fields of module are written, the others have this reason ('' for no others).
function! s:fields(module, safe, reason, ...) abort
  let l:diff = call('s:run', [a:module] + a:000)
  call TEqual(len(s:safe()), a:safe, a:module . ': the safe fields')
  let l:refused = filter(split(s:preview, "\n"), 'v:val =~# "^\\[ \\]"')
  call TEqual(map(copy(l:refused), 'matchstr(v:val, "  \\[\\zs.*\\ze\\]$")'), empty(a:reason) ? [] : repeat([a:reason], 2 - a:safe), a:module . ': the reason')
  if a:reason =~# '\%(by hand\|first\)$'
    call TMatch(s:preview, "\n\\V" . escape(a:reason, '\') . "\n", a:module . ': the reason where it is not cut off')
  endif
  call TEqual(empty(l:diff), !a:safe, a:module . ': written')
  return filter(l:diff, 'v:val !=# "+"')
endfunction
let s:twice = 'u_src stands in another `ifdef branch too, connect each by hand'
let s:pin = '.m_valid_o stands in another `ifdef branch too, connect each by hand'
let s:other = '.m_valid_o is connected in another `ifdef configuration'
let s:on = !empty(s:macro)

" ── a complete instance in each branch ─────────────────────────────────────
call s:fields('two_mods', 0, s:twice)
call s:fields('sep_blocks', 0, s:twice)
call s:fields('two_exp', 0, s:twice, 'CvConnectExport u_src.m p')
call TEqual(s:run('twice_mid', 'CvConnectGroup u_mid.u_src.m u_dst.s lk'), [], 'twice_mid: nothing is written')
call TMatch(s:said, 'twice_mid\.u_mid stands in another `ifdef branch too, connect each by hand', 'twice_mid: the reason')
let s:wires = ['+  wire [3:0] lk_data;', '+  wire lk_valid;']
let s:to_dst = ['-  dst u_dst (.clk_i (clk_i));', '+  dst u_dst (.clk_i (clk_i), .s_data_i (lk_data), .s_valid_i (lk_valid));']
let s:plain = ['-  src u_src (.clk_i (clk_i));', s:to_dst[0], '+  src u_src (.clk_i (clk_i), .m_data_o (lk_data), .m_valid_o (lk_valid));', s:to_dst[1]]
call TEqual(s:fields('names_only', 2, ''), s:wires + s:plain, 'names_only: as ever')

" ── a port that is empty in the active branch ──────────────────────────────
let s:data = ['+  wire [3:0] lk_data;', '+    .m_data_o (lk_data),', s:to_dst[0], '+  dst u_dst (.clk_i (clk_i), .s_data_i (lk_data));']
for [s:module, s:reason] in [['head_open_both', s:pin], ['list_open_both', s:pin], ['lv', s:on ? 'existing connection: mon_o' : s:pin],
      \ ['list_open_one', s:on ? s:other : 'u_src.m_valid_o() stands only inside `ifndef A, delete it first'],
      \ ['head_open_one', s:on ? s:other : 'u_src.m_valid_o() stands only inside `ifndef A, delete it first']]
  call TEqual(map(s:fields(s:module, 1, s:reason), 'substitute(v:val, "_o  (", "_o (", "")'), s:data, s:module . ': the other field only')
endfor
call TEqual(s:fields('exp_open_both', 1, s:pin, 'CvConnectExport u_src.m p')[-1], '+    .m_data_o (p_data_o),', 'exp_open_both: the other field only')

" ── a driver that is tapped ────────────────────────────────────────────────
let s:diff = s:fields('tap_exp', 2, '', 'CvConnectExport u_src.m p')
let s:if = s:on ? '+`ifdef A' : '+`ifndef A'
call TEqual(s:diff[1:4], ['+module tap_exp (', s:if, '+    output logic p_valid_o,', '+`endif'], 'tap_exp: the port in its configuration')
call TEqual(s:diff[-2:], [s:if, '+  assign p_valid_o = ' . (s:on ? 'w' : 'v') . ';'], 'tap_exp: the assign in the same one')
call TEqual(s:fields('tap_same_head', 2, '', 'CvConnectExport u_src.m p'), ['-module tap_same_head (input logic clk_i, output logic q_o);',
      \ '+module tap_same_head (input logic clk_i, output logic q_o,', '+    output logic [3:0] p_data_o,', '+    output logic p_valid_o', '+);',
      \ '+    .m_data_o (p_data_o),', '+  assign p_valid_o = v;'], 'tap_same_head: one net, no `ifdef')
call TEqual(s:fields('tap_same_twice', 1, s:twice, 'CvConnectExport u_src.m p')[-1], '+  assign p_valid_o = v;', 'tap_same_twice: one net, no `ifdef')
call s:fields('tap_diff_twice', 0, s:twice, 'CvConnectExport u_src.m p')
for s:module in ['rtap', 'rltap']
  let s:diff = s:fields(s:module, 1, s:other, 'CvConnectGroup u_mid.u_src.m u_dst.s lk')
  call TEqual(filter(s:diff, 'v:val =~# "assign\\|valid"'), [], s:module . ': no driver of one branch')
endfor
let s:diff = s:fields('rtap_same', 2, '', 'CvConnectGroup u_mid.u_src.m u_dst.s lk')
call TEqual(filter(s:diff, 'v:val =~# "assign\\|`"'), ['+  assign lk_valid_o = v;'], 'rtap_same: one net, no `ifdef')
let s:diff = s:fields('rtap_cond', s:on ? 1 : 2, s:on ? s:other : '', 'CvConnectGroup u_mid.u_src.m u_dst.s lk')
call TEqual(s:preview =~# "\ns_valid_i is driven only inside `ifndef A\n", !s:on, 'rtap_cond: the note')
let s:at = index(s:diff, '+  assign lk_valid_o = v;')
call TEqual(s:at < 0 ? [] : s:diff[s:at - 1 : s:at + 1], s:on ? [] : ['+`ifndef A', '+  assign lk_valid_o = v;', '+`endif'], 'rtap_cond: in the configuration of the connection')

" ── two complete headers of a module ───────────────────────────────────────
for [s:module, s:command, s:named] in [['exp_two', 'CvConnectExport u_src.m p', 'exp_two'], ['rt_two', 'CvConnectGroup u_mid.u_src.m u_dst.s lk', 'rt_two_mid']]
  call TEqual(s:run(s:module, s:command), [], s:module . ': nothing is written')
  call TMatch(s:said, '\<' . s:named . ' has a complete header in each `ifdef branch, write the ports and connections by hand', s:module . ': the reason')
endfor
call TEqual(sort(s:fields('two_hdr_grp', 2, '')), sort(s:wires + s:plain), 'two_hdr_grp: no port is written, no refusal')

" ── names of the same `ifdef that are not those of the instance ────────────
let s:list = ['+    .m_data_o (lk_data),', '+    .m_valid_o (lk_valid),']
call TEqual(s:fields('head_ordinary', 2, ''), s:wires + s:list + ['-    .dbg_i (buf_valid)', '+    .dbg_i (buf_valid),', '+    .s_data_i (lk_data),', '+    .s_valid_i (lk_valid)'], 'head_ordinary: connected')
call TEqual(map(s:fields('head_pre_second', 2, ''), 'substitute(v:val, "^+ \\{6}", "+    ", "")'), s:wires + s:list + s:to_dst, 'head_pre_second: connected')
call TEqual(s:fields('head_member', 2, ''), s:wires + s:list + s:to_dst, 'head_member: connected')

" ── a module that as a whole stands in one branch ──────────────────────────
let s:diff = s:fields('p_mod_else', 2, '')
call TEqual(s:diff[-2:], s:on ? ['+  psrc u_src (.clk_i (clk_i), .m_x_o (lk_x), .m_valid_o (lk_valid));', '+  pdst u_dst (.clk_i (clk_i), .s_x_i (lk_x), .s_valid_i (lk_valid));']
      \ : ['+  psrc u_src (.clk_i (clk_i), .m_z_o (lk_z), .m_valid_o (lk_valid));', '+  pdst u_dst (.clk_i (clk_i), .s_z_i (lk_z), .s_valid_i (lk_valid));'], 'p_mod_else: the empty connections are filled')

" ── an `ifdef inside the branch that the list opens in ─────────────────────
" With A it is in the other branch, which was never in doubt.
for s:module in ['scan_first', 'between_net']
  call TEqual(map(s:fields(s:module, 1, s:other), 'substitute(v:val, "_o  (", "_o (", "")'), s:data, s:module . ': the other field only')
endfor
call TEqual(s:fields('scan_exp', 1, s:other, 'CvConnectExport u_src.m p')[-1], '+    .m_data_o (p_data_o),', 'scan_exp: the other field only')
call TEqual(s:fields('between', 1, s:on ? s:other : 'u_src.m_valid_o() stands only inside `ifndef A, delete it first'), s:data, 'between: the other field only')

" ── an instance of the same name in a generate block ───────────────────────
for [s:module, s:block] in [['gen_wrap', 'g_x'], ['gen_both', 'g_y']]
  if s:on
    call TEqual(s:run(s:module), [], s:module . ': nothing is written')
    call TMatch(s:said, 'u_src is in generate block ' . s:block . ', only direct children of ' . s:module . ' can be connected', s:module . ': the reason')
  else
    call TEqual(s:fields(s:module, 2, ''), s:wires + s:plain, s:module . ': no second one')
  endif
endfor
" (Not so when only one of the two can be there.)
for s:module in ['gen_else', 'gen_seq']
  if s:on
    call TEqual(s:run(s:module), [], s:module . ': nothing is written')
    call TMatch(s:said, 'u_src is in generate block g_x, only direct children of ' . s:module . ' can be connected', s:module . ': the reason')
  else
    call s:fields(s:module, 0, 'u_src stands in another `ifdef branch too, connect each by hand')
  endif
endfor

" ── a `;` in front of the list on its line ─────────────────────────────────
call TEqual(s:fields('imp_exp', 2, '', 'CvConnectExport u_src.m p')[:1], ['+    output logic [3:0] p_data_o,', '+    output logic p_valid_o,'], 'imp_exp: the ports')
let s:new = readfile(s:dir . '/new')
call TEqual(s:new[index(s:new, '    output logic [3:0] p_data_o,') - 1], '`endif', 'imp_exp: behind the `endif')
call s:fields('toff_same', 0, 'u_src has no connection outside `ifdef or translate_off, connect one there first')

" ── a module with other parameters in each instance ────────────────────────
let s:log = s:dir . '/profile'
execute 'profile start' fnameescape(s:log)
profile func *_heads
profile func *_pins
call s:fields('many', 2, '')
profile dump
profile stop
let s:calls = join(readfile(s:log), "\n")
call TMatch(s:calls, 'FUNCTION  <SNR>\d\+_heads()\n.\{-}Called 2 times\n', 'many: the text is searched once per instance name, not per variant')
call TMatch(s:calls, 'FUNCTION  <SNR>\d\+_pins()\n.\{-}Called 3 times\n', 'many: the connections are read once')
call TDone('test_group_twice')

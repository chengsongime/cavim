" What stands in the head of an instance, in a connection or in front of the wires is
" not the same in each `ifdef branch, or synthesis leaves it out: :CvConnectGroup and
" :CvConnectExport refuse the field with the reason, or what they write is right in every
" configuration and for synthesis.  Test group_unlike_on has the macro on.
execute 'source' fnameescape(expand('<sfile>:p:h') . '/lib.vim')
set nomore hidden noswapfile
let s:macro = get(g:, 'unlike_macro', '')
let s:on = !empty(s:macro)
let s:dir = TCopyFixture('group_unlike')
call writefile((s:on ? ['+define+' . s:macro] : []) + readfile(s:dir . '/design.f'), s:dir . '/design.f')
execute 'edit' fnameescape(s:dir . '/top.sv')
call TTrue(TWaitForServer(), 'server ready')
let s:before = getline(1, '$')

" What the compiler says of errors and widths in each configuration, and of the text
" without its translate_off regions, as synthesis reads it.
function! s:lint() abort
  let [l:cut, l:off, l:out] = [[], 0, []]
  for l:line in getline(1, '$')
    let l:off = l:line =~# 'translate_off' || l:off && l:line !~# 'translate_on'
    call add(l:cut, l:off ? '' : l:line)
  endfor
  for [l:name, l:lines] in [['all.sv', getline(1, '$')], ['cut.sv', l:cut]]
    call writefile(l:lines, s:dir . '/' . l:name)
    for l:d in [[], ['+define+A']]
      call writefile(l:d + ['kids.sv', l:name], s:dir . '/lint.f')
      let l:said = systemlist('cd ' . shellescape(s:dir) . ' && lazyverilog-lint --compile-only -f lint.f 2>&1')
      let l:out += map(filter(l:said, 'v:val =~# "error\\|implicit\\|multiple"'), 'join(l:d) . " " . v:val')
    endfor
  endfor
  return l:out
endfunction
if executable('lazyverilog-lint')
  call TEqual(s:lint(), [], 'the fixture compiles')
else
  call TNote('compile checks SKIPPED (no lazyverilog-lint)')
endif

" Runs command in module, chooses the safe fields and applies them: safe is how many
" there are, reasons those of the others.  Gives the lines it added.
function! s:fields(module, safe, reasons, ...) abort
  call cursor(search('^module ' . a:module . '\>', 'nw'), 1)
  call cavim#config_set({'test_confirms': [2, 1], 'test_selects': [1, 0]})
  let g:cavim_last_confirm_preview = []
  messages clear
  execute a:0 ? a:1 : 'CvConnectGroup u_src.m u_dst.s lk'
  let s:said = execute('messages')
  let l:rows = filter(copy(g:cavim_last_confirm_preview), 'v:val =~# "^\\[[x ]\\] .* \\(->\\|<-\\) "')
  call TEqual(len(filter(copy(l:rows), 'v:val[1] ==# "x"')), a:safe, a:module . ': the safe fields')
  call TEqual(uniq(sort(map(filter(l:rows, 'v:val[1] !=# "x"'), 'matchstr(v:val, "  \\[\\zs.*\\ze\\]$")'))), sort(copy(a:reasons)), a:module . ': the reasons')
  if getline(1, '$') ==# s:before
    call TEqual(a:safe, 0, a:module . ': nothing is written')
    return []
  endif
  if executable('lazyverilog-lint')
    call TEqual(s:lint(), [], a:module . ': right in every configuration and for synthesis')
  endif
  let s:after = getline(1, '$')
  call cavim#config_set({'test_confirms': [1]})
  CvUndo
  call TEqual(getline(1, '$'), s:before, a:module . ': undone')
  return filter(copy(s:after), 'index(s:before, v:val) < 0')
endfunction
let s:export = 'CvConnectExport u_src.m p'
let s:route = 'CvConnectGroup u_mid.u_src.m u_dst.s lk'

" No step of a route, the message has the reason.
function! s:no_route(module, reason) abort
  call s:fields(a:module, 0, [], s:route)
  call TMatch(s:said, '\V' . a:module . '.u_mid' . a:reason, a:module . ': the reason')
endfunction

" ── an `ifdef between the name and the list ────────────────────────────────
let s:split = ' has an `ifdef between its name and its list, connect each by hand'
call s:fields('split_name', 0, ['u_src' . s:split] + (s:on ? ['existing connection: mon_o'] : []))
call s:fields('dst_split_name', 0, ['u_dst' . s:split] + (s:on ? ["existing connection: 1'b1"] : []))
call s:fields('e_split_name', 0, ['u_src' . s:split], s:export)
call s:fields('name_end', 0, ['u_src' . s:split])
call s:no_route('r_split_name', s:split)

" ── other parameters ───────────────────────────────────────────────────────
let s:params = ' has other parameters in another `ifdef branch, connect each by hand'
for s:module in ['param_head', 'param_split', 'split_param']
  call s:fields(s:module, 1, ['u_src' . s:params])
endfor
call s:fields('e_param_split', 1, ['u_src' . s:params], s:export)
call s:fields('r_mid_param', 1, ['u_mid' . s:params], s:route)
call s:fields('param_mid_split', 1, s:on ? ['existing connection: mon_o'] : ['.m_valid_o is connected in another `ifdef configuration'])
call s:fields('mid', 2, [], s:route)

" ── another module ─────────────────────────────────────────────────────────
let s:type = ' is another module in another `ifdef branch, connect each by hand'
for s:module in ['type_noport', 'type_noport2']
  call s:fields(s:module, 0, ['u_src' . s:type])
endfor
call s:fields('type_noport_exp', 0, ['u_src' . s:type], s:export)
call s:no_route('mid_type', s:type)
call s:fields('behind_item', 2, [])
call s:fields('multi', 2, [])

" ── what synthesis leaves out ──────────────────────────────────────────────
let s:region = ' between translate_off and translate_on, '
call s:fields('toff_mid', 1, ['u_src.m_valid_o() stands' . s:region . 'delete it first'])
call s:fields('toff_dst', 1, ['u_dst.s_valid_i() stands' . s:region . 'delete it first'])
call s:fields('e_toff_pin', 1, ['u_src.m_valid_o() stands' . s:region . 'delete it first'], s:export)
call s:fields('r_toff_mid', 1, ['u_src.m_valid_o() stands' . s:region . 'delete it first'], s:route)
call s:fields('e_toff_tap', 1, ['u_src.m_valid_o is connected' . s:region . 'connect it by hand'], s:export)
call s:fields('toff_inst', 0, ['u_src stands' . s:region . 'connect it by hand'])
call s:fields('mid_off', 0, ['u_mid stands' . s:region . 'connect it by hand'], s:route)
call s:fields('both_off', 2, [])
call s:fields('mod_off', 2, [])
call s:fields('idiom_head', 0, ['u_src' . s:type])
call s:fields('idiom_same', 0, [s:on ? 'u_src stands' . s:region . 'connect it by hand'
      \ : 'u_src has its `endif' . s:region . 'write the new connection by hand'])

" ── an `ifdef inside a connection ──────────────────────────────────────────
let s:inside = 'u_src.m_valid_o has an `ifdef inside its connection, connect it by hand'
for s:module in ['inside_split', 'pin_split']
  call s:fields(s:module, 1, [s:on ? 'existing connection: mon_o' : s:inside])
endfor
call s:fields('exp_tap', 1, [s:inside], s:export)

" ── in front of the wires ──────────────────────────────────────────────────
call s:fields('lp_both_if', s:on ? 1 : 2, s:on ? ['W is declared in another `ifdef further down, write the wire by hand'] : [])
call s:fields('lp_nested', 2, [])
call s:fields('unit_define', 2, [])
let s:at = index(s:after, '  import unit_pkg::*;')
call TEqual(s:after[s:at + 1 : s:at + 2], ['  wire [3:0] lk_data;', '  wire lk_valid;'], 'unit_define: the wires below timeunit')

" ── the name and its whole list on one line ────────────────────────────────
execute 'edit' fnameescape(s:dir . '/heads.sv')
call TTrue(TWaitForServer(), 'server ready')
let s:before = getline(1, '$')
if executable('lazyverilog-lint')
  call TEqual(s:lint(), [], 'heads.sv compiles')
endif
call s:fields('one_param', 1, ['u_src' . s:params])
call s:fields('one_param_exp', 1, ['u_src' . s:params], s:export)
call s:fields('one_type', 0, ['u_src' . s:type])
call s:fields('one_type_exp', 0, ['u_src' . s:type], s:export)
call s:fields('one_mid', 1, ['u_mid' . s:params], s:route)
call s:fields('one_semicolon', 0, ['u_src' . s:type])
call s:fields('one_behind', 2, [])
call s:fields('ordered', 1, ['u_src' . s:params])
call s:fields('param_tail', 1, ['u_src' . s:params])
call s:fields('param_behind', 1, [s:on ? 'width conflict: 8/4' : 'u_src' . s:params])
call s:fields('split_param_name', 0, ['u_src' . s:split])

" ── a second localparam of the name ────────────────────────────────────────
call s:fields('no_second', 2, [])
call s:fields('no_second_mid', 2, [], s:route)
let s:late = ['W is declared in another `ifdef further down, write the wire by hand']
for s:module in ['second_lines', 'second_list', 'second_param']
  call s:fields(s:module, s:on ? 2 : 1, s:on ? [] : s:late)
endfor

" ── the fields that the other parameters are for ───────────────────────────
call s:fields('deep_other', 4, ['u_src' . s:params])
call s:fields('deep_same', 3, ['u_src' . s:params])
call s:fields('body', 3, (s:on ? ['width conflict: 8/4'] : []) + ['u_src' . s:params])
call s:fields('some', 4, ['u_src' . s:params])
call s:fields('deep_mid', 3, s:on ? ['width conflict: 4/2', 'width conflict: 8/4'] : ['u_mid' . s:params], s:route)
call s:fields('deep_mid_other', 5, [], s:route)
call s:fields('deep_exp', 3, ['u_src' . s:params], s:export)
call s:fields('twice_a', 5, [])
call s:fields('cut', 1, (s:on ? ['width conflict: 255/15', 'width conflict: 8/4'] : ['u_src' . s:params]))

" ── many instances of the name in generate blocks ──────────────────────────
let s:text = ['module big (input logic clk_i);']
for s:n in range(6)
  let s:text += ['`ifdef M' . s:n, '  if (1) begin : g' . s:n, '    logic q;', '    always_ff @(posedge clk_i) begin', "      q <= 1'b1; end",
        \ '    src u_src (.clk_i (clk_i));', '  end', '`endif']
endfor
let s:text += ['`ifndef A', '  src u_src (.clk_i (clk_i));', '`endif', '  dst u_dst (.clk_i (clk_i));', 'endmodule',
      \ 'module many (input logic clk_i);', '  localparam int W = 4;', '  deep_src #(.W (W)) u_src (.clk_i (clk_i));',
      \ '  deep_dst #(.W (W)) u_dst (.clk_i (clk_i));', 'endmodule']
if !s:on
  call append(line('$'), s:text)
  let s:before = getline(1, '$')
  let s:log = s:dir . '/profile'
  execute 'profile start' fnameescape(s:log)
  profile func *_blocks
  profile func *_scopes
  call s:fields('big', 2, [])
  call s:fields('many', 5, [])
  profile dump
  profile stop
  call TMatch(join(readfile(s:log), "\n"), 'FUNCTION  <SNR>\d\+_blocks()\n.\{-}Called 1 time\n', 'big: its begin and end are read once')
  call TMatch(join(readfile(s:log), "\n"), 'FUNCTION  <SNR>\d\+_scopes()\n.\{-}Called 2 times\n', 'big, many: the declarations are read once for each')
endif
set nomodified

" ── only a type that is proved to be the same is connected ─────────────────
let s:deep = 'CvConnectExport u_mid.u_src.m p'
execute 'edit' fnameescape(s:dir . '/proved.sv')
call TTrue(TWaitForServer(), 'server ready')
let s:before = getline(1, '$')
if executable('lazyverilog-lint')
  call TEqual(s:lint(), [], 'proved.sv compiles')
endif
call s:fields('types', 2, ['u_src' . s:params], s:export)
call s:fields('types_mid', 2, ['u_mid' . s:params], s:deep)
call s:fields('names', 3, ['u_src' . s:params], s:export)
call TEqual(sort(map(filter(copy(s:after), 'v:val =~# "output .* p_"'), 'matchstr(v:val, "p_\\w*")')), ['p_fn_o', 'p_pkg_o', 'p_valid_o'], 'names: the fields')
call s:fields('mid_net', 1, ['u_mid' . s:params], s:deep)
for s:module in ['escaped', 'imported', 'def_both', 'def_one', 'same_type', 'same_local', 'same_macro', 'same_split', 'head_comment']
  call s:fields(s:module, 1, ['u_src' . s:params], s:export)
endfor
for s:module in ['def_mid', 'def_deep']
  call s:fields(s:module, 1, ['u_mid' . s:params], s:deep)
endfor
call s:fields('def_other', 2, [], s:export)
call s:fields('same_import', 1, ['u_src' . s:params])
call s:fields('same_module', 0, ['u_src' . s:type], s:export)
call s:fields('same_kept', 2, [])
call s:fields('inner_w', 2, [])
call s:fields('macro_w', 1, s:on ? ['u_src' . s:params] : s:late)

" ── what a parameter is made from ──────────────────────────────────────────
execute 'edit' fnameescape(s:dir . '/made_from.sv')
call TTrue(TWaitForServer(), 'server ready')
let s:before = getline(1, '$')
if executable('lazyverilog-lint')
  call TEqual(s:lint(), [], 'made_from.sv compiles')
endif
for s:module in ['value_behind', 'value_part', 'cover_sample', 'text_function', 'macro_end', 'branch_function', 'unit_words',
      \ 'fn_local', 'net_local', 'net_shaky', 'net_type', 'member_bits', 'other_param', 'if_param', 'class_param']
  call s:fields(s:module, 1, ['u_src' . s:params], s:export)
endfor
for s:module in ['fn_if', 'fn_two', 'net_bits', 'port_bits']
  call s:fields(s:module, 1, ['u_src' . s:params])
endfor
call s:fields('fn_mid', 1, ['u_src' . s:params], s:deep)
call s:fields('net_mid', 1, ['u_mid' . s:params], s:deep)
" (A field that has a connection in a branch that is off.)
for s:command in ['CvConnectGroup u_src.m u_dst.s lk', s:export]
  call s:fields('nested_pin', 1, ['.m_data_o is connected in another `ifdef configuration'], s:command)
endfor
for s:module in ['own_param', 'own_second', 'own_value', 'own_local']
  call s:fields(s:module, 1, ['u_src has another DW in another `ifdef branch of its module, connect each by hand'], s:export)
endfor
" ── how much is read: each file once, of 2000 declarations those that are asked for ──
call append(line('$'), ['module long;'] + map(range(2000), {_, n -> printf('  localparam int L%d = %d;', n, n)}) + ['endmodule'])
let s:before = getline(1, '$')
let s:log = s:dir . '/profile'
execute 'profile start' fnameescape(s:log)
profile func *_scopes
profile func *_item
call s:fields('unit_names', 3, ['u_src' . s:params], s:export)
call s:fields('net_bits', 1, ['u_src' . s:params])
profile dump
profile stop
call TMatch(join(readfile(s:log), "\n"), 'FUNCTION  <SNR>\d\+_scopes()\n *Defined: [^\n]*\nCalled 2 times\n', 'made_from: this file and kids.sv are read once each')
call TMatch(join(readfile(s:log), "\n"), 'FUNCTION  <SNR>\d\+_item()\n *Defined: [^\n]*\nCalled \d\d\= times\n', 'made_from: few declarations are read')
call s:fields('cover_same', 2, [], s:export)
call s:fields('import_other', 2, [])
call s:fields('import_fn', 2, [])
call s:fields('port_once', 2, [])
call s:fields('net_once', 2, [], s:export)
call s:fields('struct_names', 2, [], s:export)
call s:fields('header_name', 2, [])

set nomodified
execute 'edit' fnameescape(s:dir . '/plain.sv')
call TTrue(TWaitForServer(), 'server ready')
let s:before = getline(1, '$')
if executable('lazyverilog-lint')
  call TEqual(s:lint(), [], 'plain.sv compiles')
endif
call s:fields('plain_net', 2, [])
call s:fields('plain_param', 2, [], s:export)
call s:fields('plain_fn', 2, [])

set nomodified
call TDone('test_group_unlike')

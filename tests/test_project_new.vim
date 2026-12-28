" :CvProjectNew in a project with several filelists and a style of its own: it asks which
" filelist is the project, says from where its paths count, takes the layout that the
" files agree on, keeps the house style for the rest, and opens what it wrote.
execute 'source' fnameescape(expand('<sfile>:p:h') . '/lib.vim')
set nomore hidden
function! s:project(files) abort
  let l:dir = resolve(tempname())
  for [l:file, l:lines] in items(a:files)
    call mkdir(fnamemodify(l:dir . '/' . l:file, ':h'), 'p')
    call writefile(l:lines, l:dir . '/' . l:file)
  endfor
  return l:dir
endfunction
" A module with size blanks a level, its body one level in or not.
function! s:module(name, size, body) abort
  let l:in = repeat(' ', a:size)
  return ['module ' . a:name . ' (', l:in . 'input  logic a, c,', l:in . 'output logic b', ');']
        \ + map(['logic d;', 'assign b = d;', 'always_ff @(posedge c) begin', l:in . 'if (a) begin', l:in . l:in . 'd <= 1;',
        \ l:in . 'end else begin', l:in . l:in . 'd <= 0;', l:in . 'end', 'end'], '(a:body ? l:in : "") . v:val') + ['endmodule']
endfunction
" Without the project's file: the key and its value.
function! s:value(lines, key) abort
  return matchstr(get(filter(copy(a:lines), 'v:val =~# "^" . a:key . " = "'), 0, ''), '= \zs[^#]*\ze\s*\%(#.*\)\=$')->trim()
endfunction
function! s:new(dir, choice) abort
  call cavim#config_set({'test_selects': a:choice})
  messages clear
  execute 'CvProjectNew' fnameescape(a:dir)
  return getline(1, '$')
endfunction

let s:files = {'sim/all.f': [], 'syn/gates.f': ['../rtl/m1.sv']}
for s:i in range(1, 12)
  let s:files['rtl/m' . s:i . '.sv'] = s:module('m' . s:i, s:i == 1 ? 4 : 2, s:i > 1)
  call add(s:files['sim/all.f'], '../rtl/m' . s:i . '.sv')
endfor
let s:dir = s:project(s:files)
let s:toml = s:new(s:dir, ['sim/all.f'])
call TEqual(expand('%:p'), s:dir . '/lazyverilog.toml', 'the new file is open')
call TEqual(g:cavim_last_select, ['sim/all.f   (12 files)', 'syn/gates.f   (1 file)', 'none of them (write it later)'], 'asked which filelist')
call TEqual([s:value(s:toml, 'vcode'), s:value(s:toml, 'run_dir')], ['"sim/all.f"', '"sim"'], 'written, with the directory its paths count from')
call TEqual([s:value(s:toml, 'indent_size'), s:value(s:toml, 'default_indent_level_inside_outmost_block'), s:value(s:toml, 'wrap_end_else_clauses')],
      \ ['2', '1', 'false'], 'the layout of most files')
call TTrue(index(s:toml, 'indent_size = 2   # measured: 11 of 12 files') > 0, 'and it says from what')
call TEqual([s:value(s:toml, 'column_limit'), s:value(s:toml, 'register_delay'), s:value(s:toml, 'module_pattern')],
      \ ['100', 'true', '"^[A-Z][A-Z0-9_]*$"'], 'the rest is the house style')
let s:said = execute('messages')
call TMatch(s:said, 'wrote .*lazyverilog\.toml; names and #DLY are the house style (change them there); measured in your files: indent 2, module body indented, end else on one line',
      \ 'all of it said')
let s:p = cavim#eda#project_files({'filelist': s:dir . '/sim/all.f', 'filelist_flag': '-f', 'root': s:dir, 'run_dir': s:dir . '/sim'})
call TTrue(has_key(s:p.files, s:dir . '/rtl/m3.sv'), 'run_dir is right: its files exist')
if executable('lazyverilog-lint')
  let s:out = system('cd ' . shellescape(s:dir) . ' && lazyverilog-lint rtl/m2.sv 2>&1')
  call TFalse(s:out =~# 'lazyverilog\.toml', 'the server takes every key: ' . s:out)
  call TMatch(s:out, "module 'm2' does not match pattern", 'and has the naming rules on')
else
  call TNote('config check SKIPPED (no lazyverilog-lint)')
endif

" Nothing chosen: both named in a comment, and the message says what to do.
for s:choice in [[-1], [2]]
  let s:dir = s:project(s:files)
  let s:toml = s:new(s:dir, s:choice)
  call TTrue(index(s:toml, '# vcode = "rtl/files.f"   # the project filelist (found: sim/all.f, syn/gates.f)') > 0, 'no filelist chosen')
  call TEqual(s:value(s:toml, 'indent_size'), '2', 'measured from the files below')
  call TMatch(execute('messages'), 'lazyverilog\.toml; set vcode, the filelist; names', 'said')
endfor

" No clear majority, or too little to measure: the house style.  One filelist: no question.
let s:files = {'all.f': map(range(1, 9), '"rtl/m" . v:val . ".sv"')}
for s:i in range(1, 9)
  let s:files['rtl/m' . s:i . '.sv'] = s:module('m' . s:i, s:i % 2 ? 4 : 2, s:i % 2)
endfor
for s:which in ['mixed', 'small']
  if s:which ==# 'small'
    let s:files = {'all.f': ['rtl/m1.sv'], 'rtl/m1.sv': s:module('m1', 2, 1)}
  endif
  let s:dir = s:project(s:files)
  let s:toml = s:new(s:dir, [])
  call TEqual([s:value(s:toml, 'indent_size'), s:value(s:toml, 'default_indent_level_inside_outmost_block'), s:value(s:toml, 'run_dir'), s:value(s:toml, 'vcode')],
        \ ['4', '0', '', '"all.f"'], s:which . ': the house style')
  call TEqual(s:which ==# 'small' ? filter(copy(s:toml), 'v:val =~# "measured"') : [], [], s:which . ': nothing measured')
endfor
call TMatch(execute('messages'), 'lazyverilog\.toml; layout, names and #DLY are the house style (change them there)$', 'said')

" The template: how to leave the house style, no notes of our own.
let s:tpl = readfile(g:cv_root . '/templates/lazyverilog.toml')
call TEqual(filter(copy(s:tpl), 'v:val =~? "review\\|coding rule"'), [], 'no internal remarks')
call TMatch(join(s:tpl, "\n"), 'other names: enable = false in\n# \[lint\.naming\] or patterns of your own; plain <=: register_delay = false', 'how to switch the house rules off')
" A project with blanks and colons of its own: the formatter leaves them.
let s:own = ['module own #(', '  parameter int W = 1', ') (', '  input  logic clk_i,', '  output logic q_o', ');', '', '', '  localparam cfg_t Cfg = ''{',
      \ '    AddrWidth: 32,', '    IdWidth:    1,', '    Last:       0', '  };', '', '',
      \ '  if (1) begin : gen_a', '    kid i_kid (', '      .clk_i,', '      .data_i  (a),', '      .valid_i (b)', '    );', '  end', '', '',
      \ '  logic a;', '  logic [3:0] bcd;', '  assign q_o = a;', 'endmodule']
let s:house = ['module house #(', '  parameter int W = 1', ')(', '  input  logic clk_i,', '  output logic q_o', ');', '  localparam cfg_t Cfg = ''{', '    AddrWidth : 32,', '    IdWidth : 1,',
      \ '    Last : 0', '  };', '', '  if (1) begin: gen_a', '    kid i_kid (', '      .data_i (a),', '      .valid_i(b)', '    );', '  end', '',
      \ '  logic a;', '  logic [3:0] bcd;', '  assign q_o = a;', 'endmodule']
for [s:which, s:code, s:want] in [['own', s:own, ['true', '"after"', '"both"', 'true']], ['house', s:house, ['', '', '', '']]]
  let s:files = {'all.f': []}
  for s:i in range(1, 12)
    let s:files['rtl/' . s:which . s:i . '.sv'] = s:code
    call add(s:files['all.f'], 'rtl/' . s:which . s:i . '.sv')
  endfor
  let s:toml = s:new(s:project(s:files), [])
  call TEqual(map(['space_before_port_paren', 'pattern_colon_spacing', 'block_name_colon_spacing', 'keep_blank_line_count'], 's:value(s:toml, v:val)'),
        \ s:want, s:which . ': blanks before (, colons, two blank lines')
  call TEqual([s:value(s:toml, 'keep_aligned_tables'), len(filter(copy(s:toml), 'v:val =~# "^section4_min_width = -1 "'))], ['true', 1],
        \ s:which . ': tables stay, no column for the ;')
  call TEqual(len(filter(copy(s:toml), 'v:val =~# "^\\[format\\.spacing\\]"')), 1, s:which . ': one section')
  execute 'edit' fnamemodify(expand('%:p:h') . '/rtl/' . s:which . '1.sv', ':p')
  call TTrue(TWaitForServer(), s:which . ': server runs')
  CvFormat
  call TEqual(getline(3), s:code[2], s:which . ': :CvFormat leaves the module header')
endfor

" The `) (` of the header counts, on one line too, and not the one of an expression or
" an instance; two thirds of the files are enough.
for [s:heads, s:want] in [[[8, 4], 'true'], [[7, 5], '']]
  let s:files = {'all.f': []}
  for s:i in range(1, 12)
    let s:blank = s:i <= s:heads[0]
    let s:files['rtl/h' . s:i . '.sv'] = ['module h' . s:i . ' #(parameter int W = 1)' . (s:blank ? ' (' : '('), '  input logic a, c,', '  output logic b', ');',
          \ '  assign b = (a)' . (s:blank ? '& (c' : ' & (c'), '    );', '  kid #(', '    .W (1)', '  ) i_kid (', '    .a (a)', '  );', 'endmodule']
    call add(s:files['all.f'], 'rtl/h' . s:i . '.sv')
  endfor
  let s:toml = s:new(s:project(s:files), [])
  call TEqual(s:value(s:toml, 'space_before_port_paren'), s:want, s:heads[0] . ' of 12 headers have the blank')
endfor

" A name that a shell would run, and files without a second line.
let s:dir = s:project({'x`touch PWNED`/.git/HEAD': ['ref: refs/heads/main'], 'x`touch PWNED`/rtl/a.sv': s:module('a', 2, 1),
      \ 'x`touch PWNED`/rtl/b.sv': [], 'x`touch PWNED`/rtl/c.sv': ['`include "c.svh"']})
for s:i in range(1, 9)
  call writefile(s:module('m' . s:i, 2, 1), s:dir . '/x`touch PWNED`/rtl/m' . s:i . '.sv')
endfor
execute 'cd' fnameescape(s:dir)
let s:toml = s:new(s:dir . '/x`touch PWNED`', [])
call TEqual(readdir(s:dir), ['x`touch PWNED`'], 'nothing run by the name of the directory')
call TEqual(expand('%:p'), s:dir . '/x`touch PWNED`/lazyverilog.toml', 'and it is written')
call TTrue(index(s:toml, 'indent_size = 2   # measured: 10 of 10 files') > 0, 'measured; an empty file and one of one line have no vote')
for s:lines in [[], ['`include "a.svh"']]
  let s:dir = s:project({'files.f': ['a.sv'], 'a.sv': s:lines})
  call TEqual(s:value(s:new(s:dir, []), 'vcode'), '"files.f"', 'a project of ' . len(s:lines) . ' lines')
endfor

" Long filelists: their files are not all looked for before the question.
let s:files = {}
for s:i in range(1, 250)
  let s:files['rtl/m' . s:i . '.sv'] = ['module m' . s:i . ';', 'endmodule']
endfor
let s:names = map(range(1, 250), '"../rtl/m" . v:val . ".sv"')
let s:files['sim/a.f'] = s:names[:199]
for s:list in ['b', 'c', 'd', 'e']
  let s:files['sim/' . s:list . '.f'] = s:names
endfor
let s:dir = s:project(s:files)
let s:toml = s:new(s:dir, ['sim/e.f'])
call TEqual(g:cavim_last_select, ['sim/a.f   (200 files)', 'sim/b.f   (more than 200 files)', 'sim/c.f   (more than 200 files)', 'sim/d.f', 'sim/e.f', 'none of them (write it later)'],
      \ 'counted while it is cheap')
call TEqual([s:value(s:toml, 'vcode'), s:value(s:toml, 'run_dir')], ['"sim/e.f"', '"sim"'], 'one without a number can be chosen')

" Only source files count, not the lists and options among them.
let s:files = {'e.f': ['rtl/m1.sv']}
for s:i in range(1, 250)
  let s:files['rtl/m' . s:i . '.sv'] = ['module m' . s:i . ';', 'endmodule']
endfor
let s:names = map(range(1, 250), '"rtl/m" . v:val . ".sv"')
let s:files['a.f'] = s:names[:199] + ['+define+X', 'rtl/m1.sv', 'rtl/a.svh']
let s:files['b.f'] = map(range(1, 99, 2), '"-f sub/n" . v:val . ".f"') + ['+incdir+rtl', '-v rtl/m200.sv']
for s:i in range(1, 99, 2)
  let s:files['sub/n' . s:i . '.f'] = ['rtl/m' . s:i . '.sv', 'rtl/m' . (s:i + 1) . '.sv']
endfor
let s:files['c.f'] = ['-f b.f'] + s:names[:199] + ['-f e.f', 'rtl/m201.sv']
call s:new(s:project(s:files), ['a.f'])
call TEqual(g:cavim_last_select[:2], ['a.f   (200 files)', 'b.f   (101 files)', 'c.f   (more than 200 files)'], 'the files of nested lists')

" A comment in a filelist with // in it ends at its */.
let s:dir = s:project({'all.f': ['/* see http://a.b */ rtl/a.sv', '/* and http://c.d', 'rtl/x.sv // no */ rtl/b.sv', '// /* rtl/x.sv', 'rtl/*.v /*x*/'],
      \ 'rtl/a.sv': [], 'rtl/b.sv': [], 'rtl/x.sv': [], 'rtl/c.v': []})
let s:p = cavim#eda#project_files({'filelist': s:dir . '/all.f', 'root': s:dir})
call TEqual(sort(map(keys(s:p.files), 'fnamemodify(v:val, ":t")')), ['a.sv', 'all.f', 'b.sv', 'c.v'], 'comments of a filelist')

call TDone('test_project_new')

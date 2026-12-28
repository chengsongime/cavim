" :CvToml: the bundled lazyverilog.toml template goes
" into the project directory, never over an existing file; the server and
" the command-line tools accept every key in it.
execute 'source' fnameescape(expand('<sfile>:p:h') . '/lib.vim')

let s:tpl = readfile(g:cv_root . '/templates/lazyverilog.toml')
call TTrue(index(s:tpl, 'default_indent_level_inside_outmost_block = 0   # module body starts in column 0') >= 0, 'format: module body in column 0')
call TTrue(index(s:tpl, 'enable_format_on_save = false                   # :cvformat formats on demand') >= 0, 'format on save off')
call TEqual(filter(copy(s:tpl), 'v:val =~# "align_commented_code"'), ['# align_commented_code = true                   # commented-out code takes the columns of the live code around it'], 'commented-out code: named, off')
" Options of our own server.
call TTrue(index(s:tpl, 'outmost_block_units = "module"                  # class / interface / package bodies stay indented') >= 0, 'class/interface/package bodies indented')
call TTrue(index(s:tpl, 'inline_simple_bodies = true          # always #5 clk = ~clk;  repeat (5) @(posedge clk);  on one line') >= 0, 'short bodies on one line')
call TTrue(index(s:tpl, 'column_limit = 100                              # calls, parameter lists and long expressions wrap') >= 0, 'column limit 100')
call TTrue(match(s:tpl, '^keep_breaks_past_limit = true') >= 0, 'lists written over lines stay so past the limit')
call TTrue(index(s:tpl, 'wrap_long_expressions = true                    # a = b && c ... past column 100: break before &&') >= 0, 'long expressions wrap')
call TTrue(index(s:tpl, "multiline_assignment_patterns = true            # '{a: 1,  /  b: 2} written a field a line stays so") >= 0, 'patterns keep their lines')
call TTrue(index(s:tpl, 'keep_blank_lines_in_parens = true               # blank lines that group ports / connections stay; groups align apart') >= 0, 'port groups keep their blank lines')
call TTrue(index(s:tpl, 'case_item_statement_newline = true   # ST_IDLE:  /  if (go) ...  /  else ...  (if under the label)') >= 0, 'case item if on its own line')
call TTrue(index(s:tpl, 'assertion_else_inline = true         # assert property (...) else $error("...");  on one line') >= 0, 'assertion else inline')
call TTrue(index(s:tpl, 'packed_outlier_width = 16   # one very wide [..:0] does not push every port name right') >= 0, 'outlier port gives way')
call TTrue(index(s:tpl, 'align = true   # parameter / localparam: type, [dim], name and = in columns') >= 0, 'parameters aligned')
call TTrue(index(s:tpl, 'no_raw_always_exclude = ["tb/", "tb_*.sv", "*_tb.sv"]   # testbench clocks: always #5 clk = ~clk;') >= 0, 'testbenches excluded from no_raw_always')
call TEqual(filter(copy(s:tpl), 'v:val =~# "^no_raw_always ="'), ['no_raw_always = false                    # true: warn about always @(...), for projects that ask for always_ff / always_comb'], 'always @(...) is standard Verilog: no warning')
call TTrue(index(s:tpl, 'register_delay = true                    # register assignments use <= #DLY') >= 0, 'register_delay on')
call TTrue(index(s:tpl, 'delay_name = "DLY"') >= 0, 'delay name DLY')
call TEqual(filter(copy(s:tpl), 'v:val =~# "^background_compilation"'), ['background_compilation = false   # true: semantic diagnostics while you edit; :cvlint and :cvlintall have them either way'], 'an edit compiles nothing')
call TTrue(index(s:tpl, 'module_pattern = "^[A-Z][A-Z0-9_]*$"   # module names in upper case') >= 0, 'module names upper case')
" Instance names and file names, English comments,
" AutoInst lists every parameter.
call TTrue(index(s:tpl, 'instance_pattern = "^U_[A-Z0-9_]+$"    # instance names U_<NAME>') >= 0, 'instance names U_')
call TTrue(index(s:tpl, 'check_module_filename = true           # module FIFO lives in fifo.sv') >= 0, 'module/file name check on')
call TTrue(index(s:tpl, 'filename_ignore_case = true            # ... file names stay lower case') >= 0, 'file names lower case')
call TTrue(index(s:tpl, 'non_ascii = "comments"                   # comments in English; "all" also checks code and strings') >= 0, 'non-ASCII comments flagged')
call TTrue(index(s:tpl, 'parameters = "all"     # FIFO #(.DATA_WIDTH(8), .ADDR_WIDTH(4)) U_FIFO (...): every parameter, its default') >= 0, 'AutoInst lists every parameter')
" What the bundle ships is English only: templates, snippets, demo.
let s:nonascii = []
for s:f in globpath(g:cv_root, '{templates,snippets,demo}/**/*', 0, 1)
  if !isdirectory(s:f) && match(readfile(s:f, 'b'), '[^\x00-\x7f]') >= 0
    call add(s:nonascii, fnamemodify(s:f, ':.'))
  endif
endfor
call TEqual(s:nonascii, [], 'templates, snippets and demo are ASCII')
call TEqual(filter(copy(s:tpl), 'v:val =~# "^\\s*\\(input_port\\|output_port\\|register\\)_pattern"'), [], 'no port/register prefixes preset (rule 2)')
call TEqual(len(filter(copy(s:tpl), 'v:val =~# "^# \\(input_port\\|output_port\\|register\\)_pattern"')), 3, 'only as commented examples')

" vcode: the only .f file, or a commented example listing what was found.
let s:d = tempname()
call mkdir(s:d . '/rtl', 'p')
call TTrue(index(cavim#toml#text(s:d), '# vcode = "rtl/files.f"   # the project filelist') >= 0, 'no .f: commented example')
call writefile(['m.sv'], s:d . '/rtl/files.f')
call TTrue(index(cavim#toml#text(s:d), 'vcode = "rtl/files.f"   # the project filelist') >= 0, 'one .f: used')
call writefile(['m.sv'], s:d . '/sim.f')
call TTrue(index(cavim#toml#text(s:d), '# vcode = "rtl/files.f"   # the project filelist (found: sim.f, rtl/files.f)') >= 0, 'two .f: listed, not chosen')
call TEqual(filter(cavim#toml#text(s:d), 'v:val =~# "@VCODE@"'), [], 'placeholder replaced')

" :CvInfo without one says so, and which filelists there are.
let s:cwd = getcwd()
execute 'cd' fnameescape(s:d)
enew
CvInfo
let s:info = join(getbufline(cavim#ui#find_buffer('CavimPreview'), 1, '$'), "\n")
call TMatch(s:info, 'project    : none: no lazyverilog.toml (sim.f, rtl/files.f found; :cvprojectnew writes one)', ':CvInfo: no project')
call cavim#ui#close_preview()
execute 'cd' fnameescape(s:cwd)

" With a directory argument: written without asking.
call delete(s:d . '/sim.f')
execute 'CvToml' fnameescape(s:d)
call TEqual(readfile(s:d . '/lazyverilog.toml'), cavim#toml#text(s:d), ':CvToml dir writes the template')
call writefile(['# mine'], s:d . '/lazyverilog.toml')
messages clear
execute 'CvToml' fnameescape(s:d)
call TEqual(readfile(s:d . '/lazyverilog.toml'), ['# mine'], 'an existing file is not overwritten')
call TMatch(execute('messages'), 'CvProjectNew: .*lazyverilog.toml exists; not overwritten', 'and the user is told')
call TEqual(cavim#toml#command('/no/such/dir'), '', 'missing directory refused')

" Without an argument: the checkout of the current file, after asking.
let s:repo = tempname()
call mkdir(s:repo . '/.git', 'p')
call writefile(['ref: refs/heads/main'], s:repo . '/.git/HEAD')
call mkdir(s:repo . '/rtl', 'p')
call writefile(['module M;', 'endmodule'], s:repo . '/rtl/m.sv')
execute 'edit' fnameescape(s:repo . '/rtl/m.sv')
call cavim#config_set({'test_confirms': [0]})
call TEqual(cavim#toml#command(''), '', 'answer no: nothing written')
call TFalse(filereadable(s:repo . '/lazyverilog.toml'), 'no file after no')
call cavim#config_set({'test_confirms': [1]})
call TEqual(cavim#toml#command(''), s:repo . '/lazyverilog.toml', 'answer yes: written at the checkout root')
call TEqual(g:cavim.test_confirms, [], 'asked once')
messages clear
call TEqual(cavim#toml#command(''), '', 'a toml above the file: nothing written')
call TMatch(execute('messages'), 'CvProjectNew: this file already uses .*lazyverilog.toml; nothing written', 'reported')

" No checkout above the file: a stray empty .git, or one in the home directory
" (dotfiles), is none, and the template goes to the current directory.
let s:home = resolve(tempname())
let s:real_home = $HOME
let s:cwd = getcwd()
for s:d in ['/stray/.git', '/stray/rtl', '/dot/.git', '/dot/rtl', '/work1', '/work2']
  call mkdir(s:home . s:d, 'p')
endfor
call writefile(['ref: refs/heads/main'], s:home . '/dot/.git/HEAD')
for [s:sub, s:work] in [['/stray', '/work1'], ['/dot', '/work2']]
  let $HOME = s:home . '/dot'
  execute 'edit' fnameescape(s:home . s:sub . '/rtl/m.sv')
  execute 'cd' fnameescape(s:home . s:work)
  call cavim#config_set({'test_confirms': [1]})
  call TEqual(cavim#toml#command(''), s:home . s:work . '/lazyverilog.toml', s:sub . ': written to the current directory')
  call TFalse(filereadable(s:home . s:sub . '/lazyverilog.toml'), s:sub . ': nothing above the file')
endfor
let $HOME = s:real_home
execute 'cd' fnameescape(s:cwd)

" The server takes every key: the lint tool prints no config message.
let s:lint = executable('lazyverilog-lint') ? exepath('lazyverilog-lint') : ''
if empty(s:lint)
  let s:st = sort(glob(g:cv_root . '/build/stage/*/server/lazyverilog-lint', 0, 1), {a, b -> getftime(b) - getftime(a)})
  let s:lint = empty(s:st) ? '' : s:st[0]
endif
if empty(s:lint)
  call TNote('config check SKIPPED (no lazyverilog-lint)')
else
  let s:p = tempname()
  call mkdir(s:p, 'p')
  call writefile(['m.sv'], s:p . '/files.f')
  call writefile(['module M(input logic a, output logic b);', 'assign b = a;', 'endmodule'], s:p . '/m.sv')
  call writefile(cavim#toml#text(s:p), s:p . '/lazyverilog.toml')
  let s:out = system('cd ' . shellescape(s:p) . ' && ' . shellescape(s:lint) . ' m.sv 2>&1')
  call TEqual([v:shell_error, s:out], [0, ''], 'template accepted, clean module passes')
  call writefile(['module m(input logic a, output logic b);', 'assign b = a;', 'endmodule'], s:p . '/m.sv')
  call TMatch(system('cd ' . shellescape(s:p) . ' && ' . shellescape(s:lint) . ' m.sv 2>&1'), "module 'm' does not match", 'lower-case module name reported')
  " always @(...) is standard, and the only form in a .v file; the rule is there
  " for a project that turns it on.
  let s:always = ['(input clk, input d, output reg q, output reg c);', 'parameter DLY = 0.1;',
        \ 'always @(posedge clk) q <= #DLY d;', 'always @(*) c = d;', 'endmodule']
  call writefile(['module V'] + s:always, s:p . '/v.v')
  call writefile(['module S'] + s:always, s:p . '/s.sv')
  for s:f in ['v.v', 's.sv']
    let s:out = system('cd ' . shellescape(s:p) . ' && ' . shellescape(s:lint) . ' ' . s:f . ' 2>&1')
    call TEqual([v:shell_error, s:out], [0, ''], s:f . ': always @(...) passes')
  endfor
  call writefile(map(cavim#toml#text(s:p), 'substitute(v:val, "^no_raw_always = false", "no_raw_always = true", "")'), s:p . '/lazyverilog.toml')
  for s:f in ['v.v', 's.sv']
    let s:out = system('cd ' . shellescape(s:p) . ' && ' . shellescape(s:lint) . ' ' . s:f . ' 2>&1')
    call TEqual(count(s:out, 'raw always block should use'), 2, s:f . ': reported when the project asks for it')
  endfor
endif

call TDone('test_toml')

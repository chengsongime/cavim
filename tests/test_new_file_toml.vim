" A project whose lazyverilog.toml is not the house style: a new file, typed code and the
" snippets take its indent, its names and its delay rule (testdata/new_file_toml), and
" the project's own lint and :Format have nothing to say about a new file.  What a
" project in the house style and one without a toml get is in test_templates.
execute 'source' fnameescape(expand('<sfile>:p:h') . '/lib.vim')
set nomore expandtab
let s:dir = resolve(TCopyFixture('new_file_toml'))
call cavim#config_set({'extras': {'author': 'tester'}, 'test_date': '2026-12-19'})
execute 'edit' fnameescape(s:dir . '/core.sv')
call TTrue(TWaitForServer(), 'server ready')
let s:lint = executable('lazyverilog-lint')
if !s:lint
  call TNote('lint of the new files SKIPPED (no lazyverilog-lint)')
endif

function! s:leave() abort
  call feedkeys("\<Esc>", 'xt')
  call vsnip#deactivate()
endfunction

for s:file in ['pwm.sv', 'pwm_top.sv', 'pwm.v', 'pwm_pkg.sv', 'pwm_if.sv', 'tb_core.sv', 'core_tb.v']
  execute (s:file ==# 'pwm_top.sv' ? 'CvNew top' : 'edit') fnameescape(s:dir . '/' . s:file)
  call s:leave()
  let s:new = getline(1, '$')
  call TEqual(s:new, readfile(s:dir . '/expected/' . s:file), s:file . ': as the project writes it')
  call TEqual([&shiftwidth, &softtabstop], [2, 2], s:file . ': typed with the indent of the toml')
  if s:file !~# 'tb'
    call cavim#format('full', 1, line('$'))
    call TEqual(getline(1, '$'), s:new, s:file . ': :Format changes nothing')
  endif
  silent write!
  if s:lint
    let s:out = system('cd ' . shellescape(s:dir) . ' && lazyverilog-lint ' . s:file . ' 2>&1')
    call TEqual([v:shell_error, s:out], [0, ''], s:file . ": the project's lint has nothing to say")
  endif
endfor

" The last field is an empty line of the body: what is typed there stands where it
" belongs, also typed at once; blanks alone do not stay.
execute 'edit' fnameescape(s:dir . '/typed.sv')
call feedkeys("\<Tab>\<Tab>\<Tab>\<Tab>logic a;\<CR>always_comb begin\<CR>a = 1;\<CR>if (a) begin\<CR>a = 0;\<CR>end\<CR>end\<Esc>", 'xt')
let s:at = search('logic a;', 'n')
call TEqual(getline(s:at, s:at + 6), ['  logic a;', '  always_comb begin', '    a = 1;', '    if (a) begin', '      a = 0;', '    end', '  end'],
      \ 'typed after the last field')
execute 'edit' fnameescape(s:dir . '/left.sv')
call feedkeys("\<Tab>\<Tab>\<Tab>\<Tab>\<Esc>", 'xt')
call TEqual([getline('.'), search('\s$', 'n')], ['', 0], 'no blanks left behind')

" ---- snippets: no #DLY, and no parameter for it above ---------------------------------
function! s:snippet(file, word) abort
  call writefile(['module x (input logic clk, input logic rst_n);', '', 'endmodule'], s:dir . '/' . a:file)
  execute 'edit!' fnameescape(s:dir . '/' . a:file)
  call cursor(2, 1)
  " (What <C-j> does.)
  call feedkeys('S' . a:word . "\<Cmd>call cavim#extras#before_expand()\<CR>\<Cmd>call vsnip#expand()\<CR>\<Esc>", 'xt')
  call vsnip#deactivate()
  return getline(1, '$')
endfunction
let s:plain = s:snippet('snip.sv', 'fsm')
call TEqual(filter(copy(s:plain), 'v:val =~# "DLY"'), [], 'fsm with register_delay = false: no #DLY')
call TTrue(index(s:plain, '      cur_st <= IDLE;') > 0 && s:plain[1] =~# '^  typedef enum', 'two blanks: ' . string(s:plain[1:12]))
let s:toml = readfile(s:dir . '/lazyverilog.toml')
function! s:toml(from, to) abort
  call writefile(map(copy(s:toml), 'substitute(v:val, a:from, a:to, "")'), s:dir . '/lazyverilog.toml')
  call cavim#config_changed(s:dir . '/lazyverilog.toml')
endfunction
call s:toml('^register_delay = false', 'register_delay = true')
let s:delayed = s:snippet('snip.sv', 'fsm')
call TEqual([count(join(s:delayed), '<= #DLY'), match(s:delayed, 'parameter DLY = 0.1;')], [2, 1], 'true: the snippet has #DLY again')

" ---- names -------------------------------------------------------------------------
function! s:names(file) abort
  let l:n = cavim#extras#file_names(s:dir . '/' . a:file)
  return [l:n.module, l:n.tb, l:n.dut]
endfunction
let s:lower = '^module_pattern = .*'
for [s:to, s:file, s:want] in [
      \ ['module_pattern = "^[A-Z][A-Z0-9_]*$"', 'uart_tx_tb.sv', ['UART_TX_TB', 'TB_UART_TX', 'UART_TX']],
      \ ['module_pattern = "^(?:[a-z]|m_)[a-z0-9_]+$"', 'uart_tx.sv', ['uart_tx', 'uart_tx', 'uart_tx']],
      \ ['module_pattern = "^[a-z][a-z0-9_]*$"', 'Uart.sv', ['uart', 'uart', 'uart']],
      \ ['module_pattern = "^(?!x)[a-z]+$"', 'uart.sv', ['uart', 'uart', 'uart']],
      \ ['module_pattern = ""', 'Uart.sv', ['Uart', 'Uart', 'Uart']]]
  call s:toml(s:lower, escape(s:to, '\&'))
  call TEqual(s:names(s:file), s:want, s:to . ': ' . s:file)
endfor
let s:toml = map(s:toml, 'substitute(v:val, "^check_module_filename = true", "&\nfilename_ignore_case = true", "")')
let s:toml = split(join(s:toml, "\n"), "\n", 1)
call s:toml(s:lower, 'module_pattern = "^[A-Z][A-Z0-9_]*$"')
call TEqual(s:names('uart_tx.sv'), ['UART_TX', 'TB_UART_TX', 'UART_TX'], 'the house style asks for upper case')
let s:toml = filter(s:toml, 'v:val !~# "_pattern\\|naming\\|filename"')
call s:toml('^$', '')
call TEqual(s:names('uart_tx.sv'), ['UART_TX', 'TB_UART_TX', 'UART_TX'], 'a toml without naming rules: as without a toml')

" ---- 'shiftwidth': the toml's, unless the user has one --------------------------------
function! s:width(file) abort
  execute 'edit' fnameescape(s:dir . '/' . a:file)
  return [&shiftwidth, &softtabstop]
endfunction
call writefile(['module line; // vim: sw=3', 'endmodule', '// vim: sw=3'], s:dir . '/line.sv')
call writefile(['module w;', 'endmodule'], s:dir . '/w.sv')
set modeline
call TEqual(s:width('line.sv'), [3, 2], 'a modeline wins')
call TEqual(s:width('w.sv'), [2, 2], 'the toml')
let s:w = bufnr('%')
call s:toml('^indent_size = 2', 'indent_size = 3')
call TEqual([getbufvar(s:w, '&shiftwidth'), getbufvar(s:w, '&softtabstop')], [3, 3], 'a saved toml: open files follow')
setlocal shiftwidth=5
call s:toml('^indent_size = 2', 'indent_size = 2')
call TEqual([&shiftwidth, &softtabstop], [5, 2], 'a value typed since stays')

" As the bundle starts: its vimrc has 4, a ~/.vimrc comes after it.
let s:vimrc = g:cv_root . '/scripts/el7/bundle/system-vimrc'
let s:vimrc = filereadable(s:vimrc) ? s:vimrc : $VIM . '/vimrc'
function! s:started(mine, file) abort
  let l:rc = tempname() . '/vimrc'
  call mkdir(fnamemodify(l:rc, ':h'), 'p')
  call writefile(a:mine, l:rc)
  let l:out = tempname()
  call system('HOME=' . shellescape(fnamemodify(l:rc, ':h')) . ' ' . shellescape(v:progpath) . ' -N -i NONE -u NONE -X --not-a-term'
        \ . ' -c ' . shellescape('source ' . fnameescape(s:vimrc)) . ' -c ' . shellescape('source ' . fnameescape(l:rc))
        \ . ' -c ' . shellescape('source ' . fnameescape(g:cv_root . '/tests/minimal.vim'))
        \ . ' -c ' . shellescape('edit ' . fnameescape(a:file))
        \ . ' -c ' . shellescape('call writefile([&shiftwidth, &softtabstop], ' . string(l:out) . ')') . ' -c "qall!" </dev/null >/dev/null 2>&1')
  return filereadable(l:out) ? map(readfile(l:out), 'str2nr(v:val)') : ['no output']
endfunction
call TEqual(s:started([], s:dir . '/w.sv'), [2, 2], "over the 4 of the bundle's vimrc")
call TEqual(s:started(['set shiftwidth=4 softtabstop=4'], s:dir . '/w.sv'), [4, 4], 'a ~/.vimrc wins, also with the same 4')
call TEqual(s:started([], tempname() . '.sv'), [4, 4], 'no toml: 4 as before')

" ---- Select mode is said ----------------------------------------------------------
if executable('tmux') || has('terminal')
  let s:screen = term_start([v:progpath, '-Nu', g:cv_root . '/tests/minimal.vim', s:dir . '/w.sv'],
        \ {'term_rows': 24, 'term_cols': 130, 'hidden': 1, 'env': {'LC_ALL': 'C.UTF-8', 'CAVIM_TEST_RESULT': ''}})
  function! s:shows(pattern) abort
    for l:i in range(150)
      if match(map(range(1, 24), 'term_getline(s:screen, v:val)'), a:pattern) >= 0
        return 1
      endif
      sleep 100m
    endfor
    return 0
  endfunction
  call TTrue(s:shows('module w'), 'a Vim in a terminal')
  call term_sendkeys(s:screen, ':edit ' . s:dir . "/hint.sv\<CR>")
  call TTrue(s:shows('type over the field, <Tab> next field, <Esc> before a : command'), 'the hint is on the screen')
  call TTrue(s:shows('-- SELECT --'), 'in Select mode')
  call term_sendkeys(s:screen, 'X')
  call TTrue(s:shows('^\s*\d*\s*//   X\s*$') && match(map(range(1, 24), 'term_getline(s:screen, v:val)'), 'type over the field') < 0,
        \ 'gone with the next key')
  call term_sendkeys(s:screen, "\<Esc>:qall!\<CR>")
endif
call TDone('test_new_file_toml')

" Compile the shipped file list in scratch. Do not simulate a duplicate demo.
execute 'source' fnameescape(expand('<sfile>:p:h') . '/lib.vim')
let s:dir = TCopyFixture('semantic')
let s:rtl = g:cv_root . '/demo/rtl/'
let s:files = readfile(s:rtl . 'files.f')
for s:file in ['files.f'] + s:files
  let s:lines = readfile(s:rtl . s:file)
  call writefile(s:lines, s:dir . '/' . s:file)
  call TEqual(filter(copy(s:lines), 'v:val =~# "\\<[iorw]_\\w\\+\\>\\|\\<\\w\\+_[io]\\>"'), [], s:file . ': semantic names')
  call TEqual(filter(copy(s:lines), 'v:val =~# "<=" && v:val !~# "<= #DLY "'), [], s:file . ': register delay')
endfor
let s:stress = join(readfile(g:cv_root . '/demo/stress/format_stress.sv'), "\n")
call TMatch(s:stress, 'state_t cur_st, nxt_st;', 'stress FSM')
call TMatch(s:stress, '\.clk_i(clk)', 'external IP keeps formal names')
call TMatch(s:stress, '`ifdef ASSERT_ON\n[^\n]*\nassert property', 'stress assertion guard')

let s:src = 'tb_stream.sv -f files.f'
if executable('iverilog') && executable('vvp')
  let s:cmd = 'iverilog -g2012 -s TB_STREAM -o sim.out ' . s:src . ' && vvp -n sim.out'
elseif executable('vcs')
  let s:cmd = 'vcs -full64 -sverilog -timescale=1ns/1ps -top TB_STREAM ' . s:src
        \ . ' > vcs.log 2>&1 && ./simv'
else
  call TNote('Demo simulation SKIPPED (no iverilog or vcs)')
endif
if exists('s:cmd')
  let s:out = system('cd ' . shellescape(s:dir) . ' && ' . s:cmd)
  call TEqual(v:shell_error, 0, 'Demo simulation: ' . s:out)
  call TMatch(s:out, 'PASS 60 UART frames with backpressure', 'decoded complete stream')
endif
call TDone('test_semantic')

" New-file templates: every kind expands to the
" expected text (testdata/templates_expected_d plus templates_expected_c1 for RTL and top and the testbenches with the :vcs command for the FSDB), :Format with the bundled lazyverilog.toml leaves it unchanged,
" and :CvNew picks the kind, completes, and refuses non-empty buffers.
execute 'source' fnameescape(expand('<sfile>:p:h') . '/lib.vim')

let s:exp = TCopyFixture('templates_expected_d')
call writefile(cavim#toml#text(s:exp), s:exp . '/lazyverilog.toml')
call mkdir(s:exp . '/new', 'p')
call cavim#config_set({'extras': {'author': 'tester'}, 'test_date': '2026-12-19'})
call TEqual(cavim#extras#state('vim-vsnip'), 'loaded', 'vim-vsnip loaded')

call TEqual(cavim#extras#file_names('tb_core.sv'), {'module': 'TB_CORE', 'dut': 'CORE', 'tb': 'TB_CORE'}, 'tb_ prefix: TB_CORE tests CORE')
call TEqual(cavim#extras#file_names('core_tb.v'), {'module': 'CORE_TB', 'dut': 'CORE', 'tb': 'TB_CORE'}, '_tb suffix: TB_CORE tests CORE')
call TEqual(cavim#extras#file_names('chip_top.sv').module, 'CHIP_TOP', 'module name: file name in upper case')

function! s:leave() abort
  call feedkeys("\<Esc>", 'xt')
  for l:i in range(5)
    sleep 20m
    call feedkeys('', 'x')
  endfor
  call vsnip#deactivate()
endfunction

let s:cases = [['chip_top.sv', ''], ['chip_top.v', ''], ['bus_defs.svh', ''], ['bus_defs.vh', ''],
      \ ['soc_top.sv', 'top'], ['soc_top.v', 'top'], ['tb_core.sv', 'tb'], ['core_tb.v', 'tb'],
      \ ['bus_pkg.sv', 'pkg'], ['axi_if.sv', 'if']]
let s:server_ready = 0
for [s:f, s:kind] in s:cases
  let s:golden = s:f =~# '_top\.' ? TTestdata('templates_expected_c1')
        \ : filereadable(TTestdata('templates_expected_fsdb', s:f)) ? TTestdata('templates_expected_fsdb') : s:exp
  let s:path = s:exp . '/new/' . s:f
  if empty(s:kind)
    execute 'edit' fnameescape(s:path)
  else
    execute 'CvNew' s:kind fnameescape(s:path)
  endif
  call s:leave()
  call TEqual(getline(1, '$'), readfile(s:golden . '/' . s:f), s:f . ': expands as expected' . (empty(s:kind) ? ' (new file)' : ' (:CvNew ' . s:kind . ')'))
  call TTrue(empty(filter(getline(1, '$'), 'v:val =~# "^\\s*// \\(====\\|----\\)" && strdisplaywidth(v:val) != 80')), s:f . ': banners 80 columns')
  if s:f !~# 'h$'
    if !s:server_ready
      let s:server_ready = TWaitForServer()
      call TTrue(s:server_ready, 'server ready')
      sleep 300m
    endif
    let s:before = getline(1, '$')
    call TEqual(cavim#format('full', 1, line('$')), 0, s:f . ': :Format changes nothing')
    call TEqual(getline(1, '$'), s:before, s:f . ': text unchanged after :Format')
  endif
  silent write
  bwipeout!
endfor

" Compile the buffers written by Vim, including the assertion-enabled variant.
if executable('iverilog')
  for s:ext in ['v', 'sv']
    for s:flag in ['', '-DASSERT_ON']
      let s:cmd = 'cd ' . shellescape(s:exp . '/new') . ' && iverilog -g2012 -tnull '
            \ . s:flag . ' chip_top.' . s:ext . ' soc_top.' . s:ext
      let s:out = system(s:cmd . ' 2>&1')
      call TEqual(v:shell_error, 0, s:cmd . ': ' . s:out)
    endfor
  endfor
endif

" Rule 4 in the RTL and top templates; the testbench gives the DUT's name.
call TTrue(index(readfile(s:exp . '/new/chip_top.sv'), 'parameter DLY = 0.1; // register update delay (rule 4)') >= 0, 'RTL template declares DLY')
call TTrue(index(readfile(s:exp . '/new/soc_top.v'), 'parameter DLY = 0.1; // register update delay (rule 4)') >= 0, 'top template declares DLY')
call TTrue(index(readfile(s:exp . '/tb_core.sv'), 'CORE U_DUT (') >= 0, 'tb: DUT instance U_DUT of CORE')

" Fields in order: description, module name, first interface group, first block.
execute 'edit' fnameescape(s:exp . '/new/dma_ctrl.sv')
call feedkeys("Simple DMA\<Tab>DMA_CTRL2\<Tab>AXI slave\<Tab>Descriptor fetch\<Esc>", 'xt')
for s:i in range(5)
  sleep 20m
  call feedkeys('', 'x')
endfor
call TEqual([getline(3), getline(9), getline(16), getline(22), getline(34), getline(48)],
      \ ['// Module      : DMA_CTRL2', '//   Simple DMA', 'module DMA_CTRL2 #(', '    // ---- AXI slave ' . repeat('-', 80 - 22),
      \  '// Descriptor fetch', 'endmodule: DMA_CTRL2'], 'fields: description, module (mirrored), interface (banner re-padded to 80), block')
call vsnip#deactivate()
bwipeout!

" :CvNew errors and the current-buffer form.
messages clear
call TEqual(cavim#extras#new_command('pkg ' . s:exp . '/new/x.v'), 0, 'no pkg template for .v')
call TMatch(execute('messages'), 'CvNew: no pkg template for .v files (rtl, top, tb)', 'and says which kinds exist')
call TEqual(cavim#extras#new_command('fifo x.sv'), 0, 'unknown kind refused')
call TMatch(execute('messages'), 'Usage: :cvnew {rtl|top|tb|pkg|if} \[file\]', 'usage shown')
enew
call TEqual(cavim#extras#new_command('tb'), 0, 'unnamed buffer refused')
call TMatch(execute('messages'), 'CvNew: give a file name', 'asks for a name')
execute 'edit' fnameescape(s:exp . '/chip_top.sv')
let s:orig = getline(1, '$')
call TEqual(cavim#extras#new_command('tb ' . s:exp . '/chip_top.sv'), 0, 'non-empty file: no template')
call TEqual(getline(1, '$'), s:orig, 'its text unchanged')
call setline(1, s:orig)
call TEqual(cavim#extras#new_command('top'), 0, 'non-empty current buffer refused')
call TEqual(getline(1, '$'), s:orig, 'current buffer unchanged')
bwipeout!
" An empty named buffer (the file exists, empty): the template goes in.
call writefile([], s:exp . '/new/tb_alu.sv')
execute 'edit' fnameescape(s:exp . '/new/tb_alu.sv')
call TEqual(cavim#extras#new_command('tb'), 1, ':CvNew tb on the current empty buffer')
call s:leave()
call TEqual([getline(3), getline(18)], ['// Module      : TB_ALU', 'module TB_ALU;'], 'testbench TB_ALU')
bwipeout!

" Completion: kinds first, then files.
call TEqual(cavim#extras#complete_new_args('t', 'CvNew t', 7), ['top', 'tb'], 'kinds complete')
call TTrue(index(cavim#extras#complete_new_args(s:exp . '/chip', 'CvNew rtl ' . s:exp . '/chip', 200), s:exp . '/chip_top.sv') >= 0, 'then file names')
call TEqual(getcompletion('CvNew p', 'cmdline'), ['pkg'], 'through the command line')

call TDone('test_templates')

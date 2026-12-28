" Interface groups as real designs write them (core_soc, biriscv, corundum,
" E203, verilog-axi): direction marks in port names, clk_i, parameterised
" widths, errors elsewhere, shared modules, generate blocks.  The fixtures were
" written for this test; no line is taken from those designs.
execute 'source' fnameescape(expand('<sfile>:p:h') . '/lib.vim')
set nomore hidden
let s:dir = TCopyFixture('group_real')
let s:files = map(['chip.v', 'wrap.v', 'blocks.v', 'lane.v'], 's:dir . "/" . v:val')
let s:disk = map(copy(s:files), 'readfile(v:val)')
execute 'edit' fnameescape(s:files[0])
call TTrue(TWaitForServer(), 'server ready')
" The parent is known to the elaborator once the project is loaded.
function! s:elaborated(module, a, b) abort
  for l:i in range(200)
    let l:r = cavim#lsp#execute('lazyverilog.groupEndpoints', [cavim#lsp#buffer_uri(), a:module, a:a, a:b, '*'])
    if type(get(l:r, 'result', 0)) == v:t_dict && len(get(get(l:r.result, 'current', {}), 'instances', [])) == 2
      return 1
    endif
    sleep 50m
  endfor
  return 0
endfunction
call TTrue(s:elaborated('CHIP', 'U_DIST', 'U_TIMER'), 'design elaborates')
function! s:text(i) abort
  return join(bufloaded(s:files[a:i]) ? getbufline(bufnr(s:files[a:i]), 1, '$') : readfile(s:files[a:i]), "\n")
endfunction
function! s:text2(path) abort
  return join(getbufline(bufnr(a:path), 1, '$'), "\n")
endfunction
function! s:run(command, answers) abort
  call cavim#config_set({'test_confirms': a:answers})
  messages clear
  execute a:command
  return execute('messages')
endfunction
function! s:preview() abort
  return join(get(g:, 'cavim_last_confirm_preview', []), "\n")
endfunction
function! s:report(args) abort
  execute 'CvCheckGroup' a:args
  let l:t = join(getbufline(bufnr('CavimCheckGroup'), 1, '$'), "\n")
  close
  return l:t
endfunction

" ---- same level: _i/_o, clk_i, widths by name, unrelated errors ------------
call s:run('ConnectGroup U_DIST.outport0 U_TIMER.cfg tmr', [1])
let s:p = s:preview()
call TMatch(s:p, '7/7 selected, 0 conflicts', 'awvalid_o pairs with awvalid_i')
call TMatch(s:p, 'AXI mst/slv | clocks net:clk_i / net:clk_i', 'protocol, roles and clk_i recognised')
call TMatch(s:p, 'error(s) elsewhere in the design, not checked here; first: ', 'other errors are reported, not fatal')
let s:t = s:text(0)
call TMatch(s:t, 'localparam SOC_AW = 12;\nwire \[SOC_AW-1:0\] tmr_awaddr;', 'declared after the localparam it names')
call TMatch(s:t, 'wire \[BUS_W-1:0\] tmr_wdata;', 'width follows the parameter')
call TMatch(s:t, 'wire \[(BUS_W/8)-1:0\] tmr_wstrb;', 'derived width follows the parameter')
call TMatch(s:t, '\.outport0_awready_i(tmr_awready)', 'reverse field, source')
call TMatch(s:t, '\.cfg_awready_o(tmr_awready)', 'reverse field, sink')
call cavim#config_set({'test_confirms': [1]})
ConnectUndo
call TEqual(getline(1, '$'), s:disk[0], 'undo')
call s:run('ConnectGroup U_DIST.outport0 U_TIMER.cfg tmr', [1])

" ---- across a boundary: port names keep the marks, widths per module --------
call s:run('ConnectGroup U_DIST2.outport0 U_WRAP.U_TIMER.cfg per', [1])
let s:p = s:preview()
call TMatch(s:p, 'PERIPH_WRAP: fixed width (its parameters are not visible at the declaration): awaddr', 'number in a port list is announced')
call TMatch(s:p, 'new ports of PERIPH_WRAP stay open at 1 other instance(s): \S*wrap.v:19', 'other user of the module is named')
let s:t = s:text(1)
call TMatch(s:t, 'input  wire \[11:0\] per_awaddr_i,', 'body localparam cannot be used in the port list')
call TMatch(s:t, 'output wire per_awready_o,', 'boundary output marked _o')
call TMatch(s:t, 'input  wire \[DATA_W-1:0\] per_wdata_i,', 'boundary width by its own parameter')
call TMatch(s:t, '\.cfg_wdata_i(per_wdata_i)', 'leaf connection')
call TMatch(s:text(0), 'wire \[BUS_W-1:0\] per_wdata;', 'wire in the common parent has no mark')
call TMatch(s:text(0), '\.per_wdata_i(per_wdata)', 'boundary connection')

" ---- i_/o_ in front of the group --------------------------------------------
call s:run('ConnectGroup U_WBM.wb U_WBS.wb wb', [1])
call TMatch(s:text(0), 'U_WBM (.\{-}\.o_wb_cyc(wb_cyc)', 'o_wb_cyc')
call TMatch(s:text(0), 'U_WBS (.\{-}\.i_wb_cyc(wb_cyc)', 'i_wb_cyc')
call TMatch(s:text(0), 'U_WBS (.\{-}\.o_wb_ack(wb_ack)', 'o_wb_ack')

" ---- the result simulates, at the default width and at another one ----------
if executable('iverilog') && executable('vvp')
  let s:sim = TCopyFixture('group_real')
  for s:i in range(len(s:files))
    call writefile(split(s:text(s:i), "\n", 1), s:sim . '/' . fnamemodify(s:files[s:i], ':t'))
  endfor
  " no_such_name is the fixture's own error.
  call system('sed -i s/no_such_name/clk/ ' . shellescape(s:sim . '/lane.v'))
  for s:w in [32, 64]
    let s:out = system('cd ' . shellescape(s:sim) . ' && iverilog -g2005 -P TB.W=' . s:w
          \ . ' -s TB -o sim.out -f design.f tb.v && vvp -n sim.out 2>&1')
    call TMatch(s:out, 'GROUP_REAL_PASS ' . s:w, 'simulation at BUS_W=' . s:w)
  endfor
else
  call TNote('simulation SKIPPED (no iverilog)')
endif

" ---- a shared parent: checking works, editing does not ----------------------
execute 'edit' fnameescape(s:files[3])
call TTrue(TWaitForServer(), 'server ready (lane)')
call TTrue(s:elaborated('LANE', 'U_CMD', 'U_SINK'), 'LANE elaborates')
call cursor(2, 1)
let s:t = s:report('U_CMD.m_axis_desc U_SINK.s_axis_desc')
call TMatch(s:t, '^STREAM mst/slv', 'a handshake named axis is not AXI-Stream')
call TMatch(s:t, 'LANE has 2 instances', 'shared parent announced')
call TFalse(s:t =~# 'missing \l\+,\=\l*\n', 'no baseline noise for a command payload')
call TFalse(s:t =~# 'conversion', 'constant tie-off is not a conversion')
call TMatch(s:t, 'tag  missing / input', 'real difference shown')
let s:m = s:run('ConnectGroup U_CMD.m_axis_desc U_SINK.s_axis_desc x', [1])
call TMatch(s:m, 'U_CMD is in generate block g_cmd, only direct children of LANE can be connected', 'generate block refused by name')
call TEqual(getline(1, '$'), s:disk[3], 'generate block unchanged')

" ---- wiring inside a module that elaborates at several widths ---------------
let s:pipe = s:dir . '/pipe.v'
execute 'edit' fnameescape(s:pipe)
call TTrue(TWaitForServer(), 'server ready (pipe)')
call TTrue(s:elaborated('PIPE', 'U_GOOD', 'U_SINK'), 'PIPE elaborates')
let s:before = getline(1, '$')
call cursor(search('U_GOOD', 'nw'), 1)
call s:run('ConnectGroup U_GOOD.out U_SINK.in str', [1])
call TMatch(s:preview(), 'PIPE has 3 instances, all of them get this wiring: CHIP.U_PIPE0, CHIP.U_PIPE1, CHIP.U_PIPE2', 'instances announced')
call TMatch(s:text2(s:pipe), 'wire \[W-1:0\] str_data;', '8 and 16 bits: one parameterised wire')
call cavim#config_set({'test_confirms': [1]})
ConnectUndo
call TEqual(getline(1, '$'), s:before, 'undone')
call TTrue(line('.') > 10, 'undo keeps the cursor in the module')
let s:m = s:run('ConnectGroup U_GOOD.out U_FIXED.in str', [1])
call TMatch(s:preview(), 'width conflict: 16/8 in CHIP.U_PIPE1', 'fits in the first instance, not in the second')
call TMatch(s:m, 'selected conflicts, nothing changed', 'refused')
let s:m = s:run('ConnectGroup U_FSRC.out U_FDST.in str', [1])
call TMatch(s:preview(), 'width differs between instances: \[15:0\], \[31:0\] in CHIP.U_PIPE1', 'no spelling right for both')
call TEqual(getline(1, '$'), s:before, 'unchanged')

" ---- an error in the parent itself is named ---------------------------------
execute 'edit' fnameescape(s:files[0])
call append(search('^VENDOR_PLL', 'n'), 'wire bad = undeclared_name;')
call cursor(1, 1)
let s:m = s:run('ConnectGroup U_DIST.outport0 U_TIMER.cfg again', [1])
call TMatch(s:m, 'fix this error first: \S*chip.v:\d\+: use of undeclared identifier ''undeclared_name''', 'blocking error named')
call TDone('test_group_real')

" Snippet library: every snippet expands to
" text :Format with the bundled lazyverilog.toml leaves as it is, clocked
" assignments carry #DLY (coding rule 4), every snippet has a description
" for the completion menu, and the context variables (current module, next
" revision) and the banner re-padding work.
execute 'source' fnameescape(expand('<sfile>:p:h') . '/lib.vim')

let s:dir = TCopyFixture('templates_expected_d')
call writefile(cavim#toml#text(s:dir), s:dir . '/lazyverilog.toml')
call cavim#config_set({'extras': {'author': 'tester'}, 'test_date': '2026-12-19'})
call TEqual(cavim#extras#state('vim-vsnip'), 'loaded', 'vim-vsnip loaded')

let s:lib = {}
for s:ft in ['verilog', 'systemverilog']
  let s:lib[s:ft] = json_decode(join(readfile(g:cv_root . '/snippets/' . s:ft . '.json'), "\n"))
endfor

" ---- library-wide rules --------------------------------------------------------------
let s:bad = []
for s:ft in keys(s:lib)
  for [s:name, s:sn] in items(s:lib[s:ft])
    if empty(get(s:sn, 'description', ''))
      call add(s:bad, s:ft . '/' . s:name . ': no description')
    endif
    if !empty(filter(copy(s:sn.body), 'v:val =~# "^\\t* \\|^ "'))
      call add(s:bad, s:ft . '/' . s:name . ': indented with spaces (use \t)')
    endif
    " Rule 4: a nonblocking assignment in a clocked block has #DLY.
    let s:clocked = 0
    for s:l in s:sn.body
      if s:l =~# '^\s*always\%(_ff\)\= @(posedge'
        let s:clocked = 1
      elseif s:l =~# '^\s*always'
        let s:clocked = 0
      endif
      if s:clocked && s:l =~# '<=' && s:l !~# '<= #DLY '
        call add(s:bad, s:ft . '/' . s:name . ': no #DLY in "' . s:l . '"')
      endif
    endfor
  endfor
endfor
call TEqual(s:bad, [], 'descriptions, tab indentation, <= #DLY in clocked blocks')
for s:name in ['ffar', 'ffen', 'ffsr', 'cnt', 'edge', 'sync2', 'fsm', 'ram']
  for s:ft in keys(s:lib)
    call TTrue(join(s:lib[s:ft][s:name].body) =~# '<= #DLY ', s:ft . '/' . s:name . ' uses <= #DLY')
  endfor
endfor
call TEqual(sort(keys(s:lib.verilog)), sort(filter(keys(s:lib.systemverilog),
      \ 'v:val !~# "^\\%(uvm\\|asrt\\|cov\\|modport\\|tdenum\\|tdstruct\\)"')),
      \ 'Verilog library: the SystemVerilog one without UVM, assertions and types')

" The completion menu shows the description: test_extras_snippet (popup).

" ---- expansion and :Format -----------------------------------------------------------
function! s:leave() abort
  call feedkeys("\<Esc>", 'xt')
  for l:i in range(5)
    sleep 20m
    call feedkeys('', 'x')
  endfor
  call vsnip#deactivate()
endfunction

" Check actual vsnip mirrors, including channel order and reverse ready paths.
let s:signals = {
      \ 'fifo': 'wr_valid wr_ready wr_data rd_valid rd_ready rd_data',
      \ 'stream': 'in_valid in_ready in_data in_last out_valid out_ready out_data out_last',
      \ 'isp': 'isp_valid isp_ready isp_data isp_sof isp_eof isp_sol isp_eol',
      \ 'axi': ''}
let s:channels = 'awaddr awprot awvalid awready wdata wstrb wvalid wready bresp bvalid bready araddr arprot arvalid arready rdata rresp rvalid rready'
for s:role in ['axi_mst', 'axi_slv']
  let s:signals.axi .= ' ' . join(map(split(s:channels), 's:role . "_" . v:val'))
endfor
let s:server_ready = 0
let s:bad = []
let s:count = 0
for s:ft in ['verilog', 'systemverilog']
  let s:ext = s:ft ==# 'verilog' ? 'v' : 'sv'
  for [s:name, s:sn] in sort(items(s:lib[s:ft]))
    let s:file = printf('%s/snip_%s.%s', s:dir, s:name, s:ext)
    call writefile([], s:file)
    execute 'edit' fnameescape(s:file)
    setlocal expandtab shiftwidth=4 softtabstop=4
    let s:top = s:sn.body[0] =~# '^\%(module\|class\|interface\|`timescale\)'
    if s:top
      call setline(1, [''])
    else
      call setline(1, ['module T;', 'parameter DLY = 0.1;', '', '', '', 'endmodule'])
      call cursor(4, 1)
    endif
    call vsnip#anonymous(join(s:sn.body, "\n"))
    call s:leave()
    if s:top
      " The expansion starts on line 1; drop the empty line it was given.
      if empty(getline('$'))
        $delete _
      endif
    endif
    if !s:server_ready
      let s:server_ready = TWaitForServer()
      call TTrue(s:server_ready, 'server ready')
      sleep 300m
    endif
    let s:before = getline(1, '$')
    if has_key(s:signals, s:name)
      let s:decls = filter(copy(s:before), 'v:val =~# "^logic \\|^wire "')
      call TEqual(map(s:decls, 'matchstr(v:val, "\\w\\+\\ze *;")'), split(s:signals[s:name]), s:ft . '/' . s:name . ': grouped declarations')
    elseif s:name ==# 'fsm'
      call TMatch(join(s:before), 'cur_st <= #DLY nxt_st;', s:ft . ': FSM state pair')
      if s:ft ==# 'systemverilog'
        call TMatch(join(s:before), 'state_t  cur_st ; state_t  nxt_st ;', 'FSM type and order')
      endif
    endif
    if !empty(filter(copy(s:before), 'v:val =~# "\\t\\|\\s$"'))
      call add(s:bad, s:ext . '/' . s:name . ': tab or trailing blank after expansion')
    endif
    call cavim#format('full', 1, line('$'))
    let s:after = getline(1, '$')
    " Class and interface bodies too: outmost_block_units = "module" in the
    " bundled toml keeps them indented.
    if s:before !=# s:after
      call add(s:bad, s:ext . '/' . s:name . ': :Format changes it')
    endif
    let s:count += 1
    silent write
    bwipeout!
  endfor
endfor
call TEqual(s:bad, [], 'all snippets expand with 4-space indent and :Format leaves them (' . s:count . ')')
call TEqual(s:count, len(s:lib.verilog) + len(s:lib.systemverilog), 'every snippet checked')

" ---- context variables ---------------------------------------------------------------
" fsdb: the enclosing module, else the file's module name.
let s:file = s:dir . '/tb_fifo.sv'
call writefile(['module TB_FIFO_X;', '', 'endmodule', '', 'module OTHER;', '', 'endmodule'], s:file)
execute 'edit' fnameescape(s:file)
setlocal expandtab shiftwidth=4
call cursor(2, 1)
call vsnip#anonymous(join(s:lib.systemverilog.fsdb.body, "\n"))
call s:leave()
call TEqual(getline(2, 7), ['`ifdef FSDB_DUMP', 'initial begin', '    $fsdbDumpfile("TB_FIFO_X.fsdb");',
      \ '    $fsdbDumpvars(0, TB_FIFO_X, "+struct", "+packedmda");', 'end', '`endif'], 'fsdb: the enclosing module')
call cursor(line('$') - 1, 1)
call TEqual(cavim#extras#current_module(), 'OTHER', 'current module: the second module')
call setline(1, ['// header', ''])
call cursor(2, 1)
call TEqual(cavim#extras#current_module(), 'TB_FIFO', 'no module above: the file name in upper case')
bwipeout!

" tb: TB_<name>, U_DUT of the DUT named by the file, reset on the falling edge.
let s:file = s:dir . '/tb_core_x.sv'
call writefile([], s:file)
execute 'edit' fnameescape(s:file)
setlocal expandtab shiftwidth=4
call setline(1, [''])
call vsnip#anonymous(join(s:lib.systemverilog.tb.body, "\n"))
call s:leave()
let s:tb = getline(1, '$')
call TTrue(index(s:tb, 'module TB_CORE_X;') >= 0 && index(s:tb, 'CORE_X U_DUT (') >= 0
      \ && index(s:tb, 'endmodule: TB_CORE_X') >= 0, 'tb: TB_CORE_X tests CORE_X as U_DUT')
call TTrue(index(s:tb, "    @(negedge clk) rst_n = 1'b1;") >= 0, 'tb: reset released on the falling edge')
call TTrue(index(s:tb, '    $fsdbDumpfile("TB_CORE_X.fsdb");') >= 0, 'tb: fsdb file named after the testbench')
bwipeout!

" rev: the next version, today, the author.
let s:file = s:dir . '/rev.sv'
call writefile(readfile(s:dir . '/chip_top.sv'), s:file)
execute 'edit' fnameescape(s:file)
call TEqual(cavim#extras#next_revision(), '1.1', 'next revision after 1.0')
let s:row = search('^//   1\.0 ', 'n')
call append(s:row, '//   1.9      2026-12-18  tester      Something')
call TEqual(cavim#extras#next_revision(), '2.0', 'next revision after 1.9 is 2.0')
call append(s:row + 1, '')
call cursor(s:row + 2, 1)
call vsnip#anonymous(join(s:lib.systemverilog.rev.body, "\n"))
call feedkeys("Fixed FIFO full flag\<Esc>", 'xt')
call s:leave()
call TEqual(getline(s:row + 2), '//   2.0      2026-12-19  tester      Fixed FIFO full flag', 'rev row filled')
bwipeout!
call TEqual(cavim#extras#next_revision(), '1.0', 'no revision table: 1.0')

" sec2: the dashes follow the title when insert mode ends.
let s:file = s:dir . '/sec.sv'
call writefile(['module T;', '', 'endmodule'], s:file)
execute 'edit' fnameescape(s:file)
call cursor(2, 1)
call vsnip#anonymous(join(s:lib.systemverilog.sec2.body, "\n"))
call feedkeys("Write pointer and full flag\<Esc>", 'xt')
call s:leave()
call TEqual(getline(2), '// ---- Write pointer and full flag ' . repeat('-', 80 - 36), 'sec2 re-padded to 80 columns')
call TEqual(strdisplaywidth(getline(2)), 80, 'sec2 width 80')
call setline(2, '    // ---- Bus ---')
call cavim#extras#repad_banner(2)
call TEqual(getline(2), '    // ---- Bus ---', 'three dashes: not a banner, left alone')
call setline(2, '    // ---- Bus ' . repeat('-', 90))
call cavim#extras#repad_banner(2)
call TEqual(strdisplaywidth(getline(2)), 80, 'indented banner shortened to 80')
call setline(2, '// ---- ' . repeat('x', 75) . ' ----')
call cavim#extras#repad_banner(2)
call TEqual(getline(2), '// ---- ' . repeat('x', 75) . ' ----', 'long title keeps four dashes')
call cavim#config_set({'extras': {'banner_width': 0}})
call setline(2, '// ---- Bus ' . repeat('-', 90))
call cavim#extras#repad_banner(2)
call TEqual(strdisplaywidth(getline(2)), 102, 'banner_width = 0: no re-padding')
bwipeout!

call TDone('test_snippets')

" CvUpdate and a port that the module has under `ifdef: its connection is not stale
" while the macro is off, and it is not written without the `ifdef while it is on.
" The preview says which ports, under what, and what to do.
execute 'source' fnameescape(expand('<sfile>:p:h') . '/lib.vim')
set nomore hidden noswapfile

" The fixture with these macros in its toml; a:1: the lines of more.sv between its
" header and endmodule.
function! s:open(define, ...) abort
  silent %bwipeout!
  let s:dir = TCopyFixture('port_ifdef')
  let l:toml = map(readfile(s:dir . '/lazyverilog.toml'), 'v:val =~# "^define" ? "define = " . a:define : v:val')
  call writefile(l:toml, s:dir . '/lazyverilog.toml')
  if a:0
    call writefile(readfile(s:dir . '/more.sv')[:3] + a:1 + ['endmodule'], s:dir . '/more.sv')
  endif
  execute 'edit' fnameescape(s:dir . (a:0 ? '/more.sv' : '/top.sv'))
  call TTrue(TWaitForServer(), 'server ready')
  for l:i in range(100)
    if len(cavim#inst#modules()) >= 7
      break
    endif
    sleep 100m
  endfor
endfunction

" Applies the update.  Returns what was said and the pages of the preview.
function! s:update(module) abort
  let l:pages = []
  for l:confirms in [[0], [5, 0], [5, 5, 0], [1]]
    messages clear
    let g:cavim_last_confirm_preview = []
    call cavim#config_set({'test_selects': [1, 0], 'test_confirms': l:confirms})
    execute 'CvUpdate' a:module
    let l:page = get(g:cavim_last_confirm_preview, 0, '')
    let l:pages += index(l:pages, l:page) < 0 ? g:cavim_last_confirm_preview : []
  endfor
  return [execute('messages'), join(filter(l:pages, 'v:val !~# "^CvUpdate\\|^$\\|\\[y\\]"'), "\n")]
endfunction

" The lines of the list of an instance, without blanks.
function! s:body(inst) abort
  let l:text = map(getline(search('\<' . a:inst . ' (', 'nw') + 1, '$'), 'substitute(v:val, "\\s", "", "g")')
  return l:text[: index(l:text, ');') - 1]
endfunction

let s:by_hand = 'connect it by hand under the same condition'
let s:stays = '\.alarm_o stays: the module has it under `ifdef ERRCNT, put the connection under the same `ifdef by hand'

" ── the macro is on ──────────────────────────────────────────────────────
call s:open('["ERRCNT", "DFT"]')
let s:never = s:body('u_never')
let s:has = s:body('u_has')
let s:plain = s:body('u_plain')
let [s:said, s:preview] = s:update('errcnt')
call TMatch(s:said, 'CvUpdate errcnt: 4 instance(s) updated', 'the others are updated')
call TMatch(s:said, '1 instance(s) not updated: \.any_err_o is under `ifdef ERRCNT in the module: ' . s:by_hand . ' (top\.u_plain)', 'said at the end, too')
call TMatch(s:preview, '! not updated: \.any_err_o is under `ifdef ERRCNT in the module: ' . s:by_hand . ' (top\.u_plain)', 'beside a sibling without the `ifdef: by hand')
call TMatch(s:preview, 'top\.u_new\n  + \.sum_o()[^\n]*\n  ! \.any_err_o, \.alarm_o are under `ifdef ERRCNT in the module: AutoInst (:cvaction) writes them with the `ifdef', 'AutoInst can do it')
call TMatch(s:preview, 'top\.u_same\n\%(  +[^\n]*\n\)*  + \.alarm_o()', 'inside the same `ifdef: written')
call TTrue(s:preview !~# 'u_has', 'nothing to say of one that has the `ifdef')
call TEqual(s:body('u_plain'), s:plain, 'u_plain is as it was')
call TEqual(s:body('u_last'), ['.clk_i(clk_i),', '.cnt_o(b_o),', '.alarm_o(alarm[1]),', '.sum_o()'], 'u_last')
call TEqual(s:body('u_gone'), ['.clk_i(clk_i),', '/*CVstale:.gone_i(clk_i)*/', '.alarm_o(alarm[2]),', '.sum_o(),', '.cnt_o()'], 'one that no branch has is stale')
call TEqual(s:body('u_new'), ['.clk_i(clk_i),', '.cnt_o(),', '.sum_o()'], 'u_new: no conditional port')
call TEqual(s:body('u_same'), ['.clk_i(clk_i),', '.sum_o(),', '.cnt_o(),', '.any_err_o(),', '.alarm_o()'], 'u_same')
call TEqual(s:body('u_never'), s:never, 'text that is off')
call TEqual(s:body('u_has'), s:has, 'u_has')

" What the note says of AutoInst is so.
call cavim#lsp#wait_parsed(bufnr('%'), 10000)
call cursor(search('u_new (', 'nw') + 1, 6)
call cavim#config_set({'test_selects': [0], 'test_confirms': [1]})
CvAction
call TEqual(filter(s:body('u_new'), 'v:val =~# "`\\|err\\|alarm"'), ['`ifdefERRCNT', '.any_err_o(any_err_o),', '.alarm_o(alarm_o),', '`endif'], 'AutoInst writes them with the `ifdef')

" Nothing else to do: it does not say that all ports are there.
call TMatch(s:update('old')[0], 'CvUpdate: \.err_o is under `ifdef ERRCNT in the module: AutoInst (:cvaction) writes it with the `ifdef (more\.u_old)', 'ports of a header without types')

" ── and off ──────────────────────────────────────────────────────────────
call s:open('[]')
let s:has = s:body('u_has')
let [s:said, s:preview] = s:update('errcnt')
call TMatch(s:said, 'CvUpdate errcnt: 4 instance(s) updated', 'off: the others are updated')
call TMatch(s:preview, '! not updated: ' . s:stays . ' (top\.u_plain)', 'off: the connection stays')
call TMatch(s:preview, 'top\.u_gone\n  - stale port \.gone_i\n  ! ' . s:stays, 'off: beside a stale one')
call TEqual(s:body('u_plain'), s:plain, 'off: u_plain')
call TEqual(s:body('u_last'), ['.clk_i(clk_i),', '.cnt_o(b_o),', '.alarm_o(alarm[1]),', '.sum_o()'], 'off: a new port behind the one that stays')
call TEqual(s:body('u_gone'), ['.clk_i(clk_i),', '/*CVstale:.gone_i(clk_i)*/', '.alarm_o(alarm[2]),', '.sum_o(),', '.cnt_o()'], 'off: u_gone')
call TEqual(s:body('u_never'), ['.clk_i(clk_i),', '/*CVstale:.alarm_o(alarm[2])*/', '.sum_o(),', '.cnt_o()'], 'off: in the other branch it never fits')
call TEqual(s:body('u_has'), s:has, 'off: u_has')
let s:said = s:update('old')[0]
call TMatch(s:said, 'CvUpdate: \.err_o is under `ifdef ERRCNT in the module, off now, and not connected at \S*more\.sv:5: connect by hand under the same condition\. No other changes for old', 'off: the port is named')
call TTrue(s:said !~# 'have all ports', 'off: not all ports')

" ── the kinds of conditions ──────────────────────────────────────────────
call s:open('["AXI_PORT"]', ['  macros u_m (', '    .s_valid_i (clk_i),', '    .clk_i     (clk_i)', '  );',
      \ '  kid u_kid (', '    .clk_i     (clk_i),', '    .scan_en_i (clk_i),', '    .fclk_i    (clk_i),', '    .tclk_i    (clk_i)', '  );'])
let s:before = getline(1, '$')
call TMatch(s:update('macros')[0], '\.s_ready_o may be under `ifdef AXI_PORT in the module, from a macro or an `include: ' . s:by_hand . ' (more\.u_m)', 'ports that a macro writes')
let [s:said, s:preview] = s:update('kid')
call TMatch(s:preview, 'more\.u_kid\n  + \.q_o()[^\n]*\n  ! \.scan_en_i stays: [^\n]* `ifdef DFT, [^\n]*\n  ! \.fclk_i stays: [^\n]* `ifdef FPGA, [^\n]*\n  ! \.tclk_i stays: the module has it under `ifndef FPGA `ifdef FAST, ', 'nested, `elsif')
call TEqual(filter(getline(1, '$'), 'v:val !~# "q_o  *()"'), map(copy(s:before), 'v:val =~# "tclk_i" ? v:val . "," : v:val'), 'the rest stays as it was')

" The text of the module that is not saved counts.
execute 'edit' fnameescape(s:dir . '/kid.sv')
silent %substitute/^`ifdef FPGA$/`ifdef ASIC/
execute 'buffer' fnameescape(s:dir . '/more.sv')
call TMatch(s:update('kid')[0], '\.fclk_i stays: the module has it under `ifdef ASIC, ', 'the buffer, not the file')
call TDone('test_update_ifdef')

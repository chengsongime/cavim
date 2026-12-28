" A new instance gets the ports of the module without the `ifdef that they have there,
" and none of a branch that is off: the message says which, for each way to write one.
execute 'source' fnameescape(expand('<sfile>:p:h') . '/lib.vim')
set nomore hidden noswapfile

function! s:open(define) abort
  silent %bwipeout!
  let l:dir = TCopyFixture('port_ifdef')
  let l:toml = map(readfile(l:dir . '/lazyverilog.toml'), 'v:val =~# "^define" ? "define = " . a:define : v:val')
  call writefile(l:toml, l:dir . '/lazyverilog.toml')
  execute 'edit' fnameescape(l:dir . '/more.sv')
  call TTrue(TWaitForServer(), 'server ready')
  for l:i in range(100)
    if len(cavim#inst#modules()) >= 7
      break
    endif
    sleep 100m
  endfor
endfunction

" Puts an instance of a:module above endmodule, how: inst, action or complete.
" Returns its lines without blanks and the message.
function! s:new(how, module) abort
  let l:before = getline(1, '$')
  messages clear
  call cavim#config_set({'test_selects': [0], 'test_confirms': []})
  call cursor(line('$') - 1, 1)
  if a:how ==# 'inst'
    execute 'CvInst' a:module
  elseif a:how ==# 'action'
    call setline('.', '  ' . a:module . ' u_new ();')
    call cavim#lsp#wait_parsed(bufnr('%'), 10000)
    call cursor(line('.'), 5)
    CvAction
  else
    call setline('.', '  ' . a:module)
    call cavim#inst#expand(line('.'), a:module, 'u_new')
  endif
  let l:said = filter(split(execute('messages'), "\n"), 'v:val =~# "Inst"')
  let l:new = filter(getline(1, '$'), 'index(l:before, v:val) < 0')
  silent %delete _
  call setline(1, l:before)
  call cavim#lsp#wait_parsed(bufnr('%'), 10000)
  return [join(map(l:new, 'substitute(v:val, "\\s", "", "g")')), join(l:said, "\n")]
endfunction

let s:off = 'not written, off now: .fclk_i (`ifdef FPGA), .tclk_i (`ifndef FPGA `ifdef FAST)'
call s:open('["ERRCNT", "DFT", "AXI_PORT"]')
for [s:how, s:who] in [['inst', 'Inst'], ['action', 'AutoInst'], ['complete', 'Inst']]
  let [s:new, s:said] = s:new(s:how, 'kid')
  call TMatch(s:new, '\.clk_i([^ ]* \.scan_en_i([^ ]* \.q_o([^ ]* \.scan_o(', s:how . ': the ports as before')
  call TEqual(s:said, '[Cavim] ' . s:who . ' kid: put .scan_en_i, .scan_o under `ifdef DFT by hand, as in the module; ' . s:off, s:how . ': what is under `ifdef')
endfor
call TEqual(s:new('inst', 'old')[1], '[Cavim] Inst old: put .err_o under `ifdef ERRCNT by hand, as in the module', 'nothing is off')
call TEqual(s:new('inst', 'macros')[1], '[Cavim] Inst macros: check .s_valid_i, .s_ready_o, maybe under `ifdef AXI_PORT, as in the module', 'from a macro')
call TEqual(s:new('inst', 'more')[1], '', 'a module without `ifdef: no word')

" Inside the same `ifdef there is nothing to put.
call append(line('$') - 1, ['`ifdef DFT', '', '`endif'])
call cavim#lsp#wait_parsed(bufnr('%'), 10000)
messages clear
call cursor(line('$') - 2, 1)
CvInst kid u_in
let s:said = filter(split(execute('messages'), "\n"), 'v:val =~# "Inst"')
call TEqual(s:said, ['[Cavim] Inst kid: ' . s:off], 'inside the same `ifdef')

call s:open('[]')
for [s:how, s:who] in [['inst', 'Inst'], ['action', 'AutoInst'], ['complete', 'Inst']]
  let [s:new, s:said] = s:new(s:how, 'kid')
  call TTrue(s:new !~# 'scan', s:how . ', off: not written')
  call TEqual(s:said, '[Cavim] ' . s:who . ' kid: not written, off now: .scan_en_i, .scan_o (`ifdef DFT), .fclk_i (`ifdef FPGA), .tclk_i (`ifndef FPGA `ifdef FAST)', s:how . ', off: said')
endfor

" ── how a header can be written ──────────────────────────────────────────
execute 'edit' fnameescape(expand('%:p:h') . '/styles.sv')
let s:header = cavim#inst#header('styles', [])
let s:under = {}
for s:name in s:header.names
  let s:under[s:name] = cavim#inst#under(s:header, s:name, []).text
endfor
call TEqual(filter(copy(s:under), '!empty(v:val)'), {'only_fpga_i': '`ifdef FPGA', 'a_i': '`ifdef A', 'a_not_b_i': '`ifdef A `ifndef B',
      \ 'a_b_c_o': '`ifdef A `ifdef B `ifdef C', 'a_b_not_c_o': '`ifdef A `ifdef B `ifndef C', 'twice_i': '`ifdef B or `ifndef B `ifdef C',
      \ 'dbg_o': 'translate_off', 'scan_i': '`ifdef DFT', 'plain_i': '`ifndef DFT'}, 'each with its conditions')
call TEqual(filter(keys(s:under), 'empty(s:under[v:val])'), filter(keys(s:under), 'index(["always_i", "same_i", "either_io", "explicit_i", "bus", "last_i"], v:val) >= 0'), 'these are always there')
call TEqual(cavim#inst#under(s:header, 'a_not_b_i', [['A', 1]]).text, '`ifndef B', 'what the instance is under does not count')
call TEqual(cavim#inst#under(s:header, 'a_i', [['A', 0]]).text, '', 'never there beside it')
call TEqual(cavim#inst#places([]), [], 'an empty file')
call TEqual(cavim#inst#header('no_such_module', []), {}, 'no such module')
call TDone('test_inst_ifdef')

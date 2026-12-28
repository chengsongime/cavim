" The generators on code they used to break: AutoWire (parameters in the
" child's body, declarations over several lines, `ifdef, an unknown module),
" AutoFunc (offered on the name, inside an expression), AutoInst (comments),
" AutoFF (partial assignment, package enum).
execute 'source' fnameescape(expand('<sfile>:p:h') . '/lib.vim')
set nomore hidden
let s:dir = TCopyFixture('autogen')
function! s:sh(cmd) abort
  return trim(system('cd ' . shellescape(s:dir) . ' && ' . a:cmd))
endfunction
function! s:open(file) abort
  execute 'edit' s:dir . '/' . a:file
  call TWaitForServer()
  call cavim#lsp#wait_parsed(bufnr('%'))
endfunction
" The menu with the cursor on a:pat; a:pick is the entry to take.
function! s:menu(pat, pick) abort
  call cursor(1, 1)
  call search(a:pat)
  let g:cavim.test_selects = [a:pick]
  call cavim#codeaction#command(0, line('.'), line('.'))
  return g:cavim_last_select
endfunction
call s:open('kid.v')
call TTrue(TWaitForServer(), 'server ready')
" Its module is in the index once AutoInst is offered on an instance of it.
call s:open('inst.sv')
for s:i in range(75)
  if match(s:menu('u_kid', -1), 'AutoInst: expand kid') >= 0 | break | endif
  sleep 200m
endfor

" ---- AutoInst ----------------------------------------------------------------
call TTrue(match(s:menu('\.q (q)', -1), 'AutoInst: expand kid') >= 0, 'offered below a comment with a ;')
call s:menu('u_kid', 'AutoInst: expand kid')
let s:text = join(getline(1, '$'), "\n")
for s:c in ['// clocks\n', '\.clk *(clk), *// main; 50 MHz\n', '/\* data \*/\_s*\.d *(d), *// from top\n', '\.flag *(flag)']
  call TMatch(s:text, s:c, 'AutoInst keeps ' . s:c)
endfor

" ---- AutoWire ----------------------------------------------------------------
call s:open('wire.v')
call search('u_kid')
let g:cavim.test_confirms = [1]
call TEqual(cavim#codeaction#autowire(), 1, 'AutoWire applied')
call TEqual(getline(8, 11), ['  wire [3:0] k_q;', '  wire [1:0] k_f;', '', '`ifndef SYN'],
      \ 'below the whole declaration, outside the `ifdef, above the first use, with the widths of the instance')
silent write
if executable('iverilog')
  for s:def in ['', '-DSYN']
    call TEqual(s:sh('iverilog -g2005 -s tb -o w.vvp ' . s:def . ' kid.v wire.v && vvp -n w.vvp'), 'a901', 'simulates ' . s:def)
  endfor
endif

call s:open('vendor.v')
let s:orig = getline(1, '$')
let g:cavim.test_confirms = []
unlet! g:cavim_last_confirm
call TEqual(cavim#codeaction#autowire(), 0, 'nothing to add')
call TEqual(getbufline('CavimPreview', 1, '$'),
      \ ['Failed to add:', '  ip_q  (module vendor_ip is not in the project)'], 'the preview says why')
call TFalse(exists('g:cavim_last_confirm'), 'no question')
call TEqual(getbufline('vendor.v', 1, '$'), s:orig, 'file unchanged')
call cavim#ui#close_preview()

" ---- AutoFunc ----------------------------------------------------------------
call s:open('func.sv')
call TTrue(match(s:menu('assign o', -1), 'AutoFunc') < 0, 'not offered off the name')
call s:menu('= \zsadd({', 'AutoFunc: expand function call')
call TEqual(substitute(join(getline(5, line('$') - 2), ''), '\s\+', '', 'g'),
      \ "assigno=add(.aa({x[3:0],y[3:0]}),.bb(y))+8'd1;", 'expanded inside the expression')
call TTrue(match(s:menu('add(x, /', -1), 'AutoFunc: .*(unavailable: the call has comments') >= 0, 'refused with the reason')
silent write
if executable('verilator')
  " (iverilog has no named function arguments)
  call TEqual(s:sh('verilator --lint-only -Wno-fatal func.sv 2>&1 | grep %'), '', 'compiles')
endif

" ---- AutoFF ------------------------------------------------------------------
call s:open('ff.sv')
let g:cavim.test_confirms = [1]
let g:cavim.test_selects = ['AutoFF All: insert all FF assignments', 'pk::M_A']
call search('always_ff')
call cavim#codeaction#command(0, line('.'), line('.'))
call TEqual(filter(getline(1, '$'), 'v:val =~# "<="'),
      \ ["      cnt <= '0;", '      mode <= pk::M_A;', '      cnt[3:0] <= d;', '      mode <= nxt_mode;'],
      \ 'the enum gets a member, the hand-written branch stays')
call TDone('test_autogen')

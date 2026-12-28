" :CvImpact and :CvUpdate on update_rtl: a complete
" result says so, and every instance gets its ports.
execute 'source' fnameescape(expand('<sfile>:p:h') . '/lib.vim')
set nomore hidden noswapfile

let s:dir = TCopyFixture('update_rtl')
let s:top = s:dir . '/top.sv'
let s:orig = readfile(s:top)
" A cell with more uses than slang's error limit (64), all with a port it no
" longer has.
let s:many = 70
call writefile(['module ARRAY (input wire d, output wire [' . (s:many - 1) . ':0] q);']
      \ + map(range(s:many), 'printf("  CEL C%d (.d(d), .scan(d), .q(q[%d]));", v:val, v:val)') + ['endmodule'], s:dir . '/array.sv')
call writefile(['array.sv'], s:dir . '/design.f', 'a')
call writefile(map(readfile(s:dir . '/lazyverilog.toml'), 'v:val =~# "^top" ? "" : v:val'), s:dir . '/lazyverilog.toml')

function! s:run(command, confirms, ...) abort
  call cavim#config_set({'test_confirms': copy(a:confirms), 'test_selects': a:0 ? copy(a:1) : []})
  let g:cavim_last_confirm_preview = []
  messages clear
  execute a:command
  let s:preview = join(g:cavim_last_confirm_preview, "\n")
  return execute('messages')
endfunction

function! s:impact(module) abort
  let l:msg = s:run('CvImpact ' . a:module, [])
  let l:out = [getloclist(0, {'title': 1}).title] + map(getloclist(0), 'v:val.text')
  lclose
  return l:out
endfunction

function! s:compile(tag, options) abort
  silent! wall
  if executable('iverilog')
    let l:out = systemlist('cd ' . shellescape(s:dir) . ' && iverilog -g2012 -Wall ' . a:options . ' -o /dev/null -f design.f')
    call TEqual(filter(l:out, 'v:val =~# "error\\|u_[ab]_\\|qn"'), [], a:tag . ': compiles with ' . a:options)
  endif
endfunction

if !executable('iverilog')
  call TNote('compile checks SKIPPED (no iverilog)')
endif
execute 'edit' fnameescape(s:dir . '/unit.sv')
call TTrue(TWaitForServer(), 'server ready')
sleep 750m

" ── 16: undeclared nets ──────────────────────────────────────────────────
let s:got = s:impact('UNIT')
call TEqual(s:got[0], 'CvImpact UNIT [current] 3/4 instances affected', '16: a 1-bit net does not count')
call TEqual(filter(copy(s:got), 'v:val =~# "U_NETS"'), [
      \ 'TOP.U_NETS.U_ONE  IMPLICIT NET  full full_n',
      \ 'TOP.U_NETS.U_TWO  WIDTH MISMATCH  tag formal 3, actual 1 (tag_n, implicit net)'], '16: named as what they are')

" ── 6, 14: 70 stale connections ──────────────────────────────────────────
let s:got = s:impact('CEL')
call TEqual([s:got[0], len(s:got)], [printf('CvImpact CEL [current] %d/%d instances affected', s:many, s:many), 2 * s:many + 1], '14: complete, not partial')
call s:run('CvUpdate CEL', [1], [1, 0])
let s:array = join(readfile(s:dir . '/array.sv'), "\n")
call TEqual([len(split(s:array, '/\* CV stale: \.scan(d) \*/', 1)), len(split(s:array, '\.qn()', 1))], [s:many + 1, s:many + 1], '06: every instance is updated')
call TEqual(s:impact('CEL')[0], printf('CvImpact CEL [current] 0/%d instances affected', s:many), '06: nothing is left')

" ── 7: a member with the port's name is no connection ────────────────────
let s:pages = ''
for s:n in range(3)
  call s:run('CvUpdate UNIT', [3] + repeat([5], s:n) + [0], [1, 0])
  let s:pages .= s:preview . "\n"
endfor
call s:run('CvUpdate UNIT', [3, 1], [1, 0])
let s:preview = s:pages
call TEqual(len(split(s:preview, 'keep conditional or commented \.flush', 1)), 2, '07: only the commented one is kept')
call TMatch(s:preview, 'U_LANE\.U_A\_.*+ \.flush()\_.*U_LANE\.U_B\_.*keep conditional or commented \.flush', '07: U_A gets its port')
" ── 8: widths of the new wires ───────────────────────────────────────────
let s:text = join(readfile(s:top), "\n")
call TMatch(s:text, '  wire \[DATA_W-1:0\] u_a_dout;', '08: the parameter of the parent')
call TMatch(s:text, '  wire \[HALF-1:0\] u_b_dout;', '08: a localparam in front of the instance')
call TMatch(s:text, '  wire \[2:0\] u_a_tag;', '08: a number for a macro')
call TMatch(s:preview, '! fixed width (a macro, package or function sets it): u_a_tag', '08: which is announced')
call TEqual(len(split(s:preview, 'fixed width', 1)), 3, '08: and nothing else')
call s:compile('08', '-s TOP')
call s:compile('08', '-s LANE -PLANE.DATA_W=32')

" ── 14: the module is not saved yet when its users are ───────────────────
call TEqual(getloclist(0, {'context': 1}).context.partial, 0, '14: complete after an update')
call setline(search('input wire flush', 'nw'), '    input wire stall,')
call setline(search('\~flush', 'nw'), '  assign dout = din & {W{go & ~stall & clk}};')
call s:run('CvUpdate UNIT', [1, 1], [1, 0])
let s:text = join(readfile(s:top), "\n")
call TMatch(s:text, '\n    \.full (u_a_full),\n    \.stall ()\n  );\_.*\n    \.full (u_b_full),\n    \.stall ()\n  );', '14: updated')
call TEqual(count(s:text, '/* CV stale: .flush(clk) */ .din(4''h1)'), 2, '14: a connection with a net stays as a comment')
call TFalse(s:text =~# '\.flush ()', '14: an empty one goes')
let s:title = getloclist(0, {'title': 1}).title
call TEqual(s:title, 'CvImpact UNIT [disk] 4/4 instances affected', '14: complete although the file on disk is the old module')
lclose
call TDone('test_update_rtl')

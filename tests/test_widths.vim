execute 'source' fnameescape(expand('<sfile>:p:h') . '/lib.vim')
set nomore columns=180
let s:dir = TCopyFixture('widths')
execute 'edit' fnameescape(s:dir . '/top.sv')
call TTrue(TWaitForServer(), 'server ready')
sleep 600m

function! s:popup() abort
  let l:id = popup_list()[0]
  let l:text = join(getbufline(winbufnr(l:id), 1, '$'), "\n")
  call popup_close(l:id)
  return l:text
endfunction

call search('u8')
normal K
let s:t = s:popup()
call TMatch(s:t, 'top.u8 (fifo)', 'K resolves instance')
call TMatch(s:t, 'W: 8 (default)', 'default')
call TMatch(s:t, 'small_q .*8 bits, signed', 'signed output')
call search('bus\[39')
CvWidth
let s:t = s:popup()
call TMatch(s:t, 'W: default 8 -> override 4 \* UNIT -> 32', 'override')
call TMatch(s:t, 'DEPTH: default W \* 2 -> 64', 'derived parameter')
call TMatch(s:t, 'ADDR: default \$clog2(DEPTH) -> 6', 'localparam')
call TMatch(s:t, 'input  *i_data  *logic \[W-1:0\] -> logic\[31:0\]  *32 bits  *| bus\[39:8\]  32 bits\%(\n\|$\)', 'actual slice')
CvWidth top.u_unknown
let s:t = s:popup()
call TMatch(s:t, 'UNKNOWN_W -> ? (unresolved)', 'failed override')
call TMatch(s:t, 'logic \[W-1:0\] -> ? (unresolved)', 'retain symbolic declaration')
CvWidth top.u_check
call TMatch(s:popup(), 'WIDTH MISMATCH: 48 -> 64 bits', 'before implicit conversion')

" An instance with more rows than the popup: the scroll keys of the hover, the
" cursor and the text stay.
let s:tall = &lines
set lines=9
call search('bus\[39')
let s:pos = getcurpos()
CvWidth
let s:id = popup_list()[0]
call TMatch(popup_getoptions(s:id).title, '^ \d\+ lines: Ctrl-F, Ctrl-B $', 'the title says that there is more')
call TEqual(popup_getpos(s:id).firstline, 1, 'from the first row')
call feedkeys("\<C-F>", 'xt')
call TTrue(popup_getpos(s:id).firstline > 1, 'Ctrl-F scrolls it')
let s:first = popup_getpos(s:id).firstline
call feedkeys("\<C-B>", 'xt')
call TTrue(popup_getpos(s:id).firstline < s:first, 'Ctrl-B goes back')
call TEqual(getcurpos(), s:pos, 'the cursor has not moved')
call feedkeys("\<Esc>", 'xt')
call TEqual(popup_list(), [], '<Esc> closes it')
let &lines = s:tall

let s:r = cavim#width#route(cavim#lsp#buffer_uri(), 'top.u_unknown', 'o_data', 'top.u64', 'i_data')
call TEqual(s:r.range, '', 'never substitute destination width for an unknown source')
call TMatch(s:r.warning, 'WIDTH UNRESOLVED', 'unknown port requires confirmation')
let s:r = cavim#width#route(cavim#lsp#buffer_uri(), 'top.u32', 'o_data', 'top.u_auto', 'i_data')
call TMatch(s:r.warning, 'TYPE MISMATCH', 'same width but different signedness')

let s:before = getline(1, '$')
let g:cavim.test_inputs = []
let g:cavim.test_confirms = [0]
call cavim#connect#start('top.u48.o_data', 'top.u64.i_data')
call TMatch(g:cavim_last_confirm, 'WIDTH MISMATCH: 48 -> 64 bits', 'separate confirmation')
call TEqual(getline(1, '$'), s:before, 'cancel keeps buffer')
call TEqual(readfile(s:dir . '/top.sv'), s:before, 'cancel keeps disk')
" Width confirmed, e renames the recommended wire to bridge, confirmed again, applied.
let g:cavim.test_inputs = ['bridge']
let g:cavim.test_confirms = [1, 2, 1, 1]
call cavim#connect#start('top.u32.o_data', 'top.u64.i_data')
call TEqual([g:cavim.test_inputs, g:cavim.test_confirms], [[], []], 'bridge: all answers used')
" The parent's own localparam, as the interface table writes it.
call TMatch(join(getline(1, '$'), "\n"), 'logic signed \[(4 \* UNIT)-1:0\] bridge;', 'bridge with the parent''s parameter')
" Supply only the deliberately unresolved parameter in the simulation copy.
let s:rtl = getline(1, '$')
call insert(s:rtl, '    localparam int UNKNOWN_W = 8;', 1)
call writefile(s:rtl, s:dir . '/connected.sv')
let s:src = ' tb.sv connected.sv fifo.sv sink.sv'
if executable('iverilog') && executable('vvp')
  let s:cmd = 'iverilog -g2012 -s tb -o sim.out' . s:src . ' && vvp -n sim.out'
elseif executable('vcs')
  let s:cmd = 'vcs -full64 -sverilog -top tb -o simv' . s:src . ' > vcs.log 2>&1 && ./simv'
endif
if exists('s:cmd')
  let s:out = system('cd ' . shellescape(s:dir) . ' && ' . s:cmd)
  call TEqual(v:shell_error, 0, 'bridge simulation')
  call TMatch(s:out, 'SIM signed bridge OK', 'sign extension into 64-bit sink')
else
  call TNote('simulation SKIPPED (no iverilog or vcs)')
endif
let g:cavim.test_confirms = [1]
ConnectUndo
call TEqual(getline(1, '$'), s:before, 'undo concrete bridge')
call search('u_auto')
" The undo changed the buffer: wait until the server has parsed it again
" (under load :CvAutoWire could otherwise ask about the old text).
call cavim#lsp#wait_parsed(bufnr('%'))
for s:i in range(100)
  let s:p = cavim#lsp#execute('lazyverilog.autowirepreview', [cavim#lsp#buffer_uri(), line('.') - 1])
  if s:p.ok && !empty(s:p.result)
    break
  endif
  sleep 100m
endfor
let g:cavim.test_confirms = [1]
CvAutoWire
call TMatch(join(g:cavim_last_confirm_preview, "\n"), 'top.u_auto .*32 bits, signed.*w_auto.*implicit net', 'AutoWire preview')
call TMatch(join(getline(1, '$'), "\n"), 'logic signed \[31:0\] w_auto;', 'AutoWire declaration')
call TDone('test_widths')

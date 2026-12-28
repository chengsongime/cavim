execute 'source' fnameescape(expand('<sfile>:p:h') . '/lib.vim')
set nomore hidden
let s:dir = TCopyFixture('group_route')
let s:top = s:dir . '/top.sv'
let s:left = s:dir . '/left.sv'
let s:right = s:dir . '/right.sv'
let s:files = [s:top, s:left, s:right]
let s:disk = map(copy(s:files), 'readfile(v:val)')
execute 'edit' fnameescape(s:top)
call TTrue(TWaitForServer(), 'server ready')
sleep 750m
call setline(4, 'endmodule // prior edit')
let s:before = getline(1,'$')
function! s:text(path) abort
  return join(bufloaded(a:path) ? getbufline(bufnr(a:path),1,'$') : readfile(a:path), "\n")
endfunction
function! s:route(confirm) abort
  call cavim#config_set({'test_confirms': [a:confirm]})
  ConnectGroup U_ISP.U_SRC.out U_DMA.U_DST.in isp
endfunction
call TFalse(bufloaded(s:left) || bufloaded(s:right), 'initially closed')
call s:route(0)
call TEqual(getline(1,'$'), s:before, 'cancel buffer')
call TEqual(map(copy(s:files), 'readfile(v:val)'), s:disk, 'cancel disk')
call TFalse(bufloaded(s:left) || bufloaded(s:right), 'cancel keeps files closed')
let s:preview = join(get(g:, 'cavim_last_confirm_preview', []), "\n")
call TMatch(s:preview, '3 files, 6 ports, 3 wires, 4 instances, 1 existing drivers', 'impact summary')
call TMatch(s:preview, 'left.sv', 'boundary shown')
call s:route(1)
let s:after = map(copy(s:files), 's:text(v:val)')
call TMatch(s:after[0], 'wire \[11:0\] isp_data;', 'root width')
call TEqual(count(s:after[0], '.isp_ready(isp_ready)'), 2, 'reverse root')
call TMatch(s:after[1], 'output wire \[11:0\] isp_data', 'left boundary')
call TMatch(s:after[1], 'input wire isp_ready', 'left reverse port')
call TMatch(s:after[1], '\.out_data(local_data), // keep', 'old driver')
call TMatch(s:after[1], 'assign isp_data = local_data;', 'tap')
call TMatch(s:after[1], 'assign monitor = local_data\[11\];', 'old load')
call TMatch(s:after[2], 'module RIGHT (\n    input wire \[11:0\] isp_data', 'portless module')
call TMatch(s:after[2], 'output wire isp_ready', 'reverse driver')
call TMatch(s:after[2], '\.in_ready(isp_ready)', 'sink drives ready')
" top.sv is the active buffer, so the edit is saved whole or not at all:
" no file is written.
call TEqual(map(copy(s:files), 'readfile(v:val)'), s:disk, 'no file written while the active buffer stays unsaved')
call TTrue(getbufvar(bufnr(s:left), '&modified') && getbufvar(bufnr(s:right), '&modified'), 'hidden files hold the change')
" Simulate exactly what the buffers contain without saving the active file.
if executable('iverilog') && executable('vvp')
  let s:sim = 'iverilog -g2012 -s TB -o sim.out -f design.f tb.sv && vvp -n sim.out'
elseif executable('vcs')
  let s:sim = 'vcs -full64 -sverilog -top TB -f design.f tb.sv -o simv > vcs.log 2>&1 && ./simv'
else
  let s:sim = ''
endif
if !empty(s:sim)
  let s:copy = TCopyFixture('group_route')
  for s:f in s:files
    call writefile(getbufline(bufnr(s:f),1,'$'), s:copy . '/' . fnamemodify(s:f, ':t'))
  endfor
  let s:out = system('cd ' . shellescape(s:copy) . ' && ' . s:sim . ' 2>&1')
  call TEqual(v:shell_error, 0, 'RTL simulation: ' . s:out)
  call TMatch(s:out, 'C5_ROUTE_PASS', 'both directions and retained monitor')
else
  call TNote('simulation SKIPPED (no iverilog or vcs)')
endif
call s:route(1)
call TEqual(map(copy(s:files), 's:text(v:val)'), s:after, 'repeat no duplicates')
call cavim#config_set({'test_confirms':[1]})
ConnectUndo
call TEqual(getline(1,'$'), s:before, 'undo keeps prior edit')
call TEqual(map(copy(s:files), 'readfile(v:val)'), s:disk, 'undo restores disk')
call TEqual(s:text(s:left), join(s:disk[1],"\n"), 'undo left buffer')
call TEqual(s:text(s:right), join(s:disk[2],"\n"), 'undo right buffer')
call cavim#config_set({'autowrite_workspace_edits': 0})
call s:route(1)
call TEqual(map(copy(s:files), 's:text(v:val)'), s:after, 'loaded boundaries same result')
call TEqual(map(copy(s:files), 'readfile(v:val)'), s:disk, 'autowrite disabled')
call cavim#config_set({'test_confirms': [1]})
ConnectUndo
call TEqual(s:text(s:right), join(s:disk[2],"\n"), 'unsaved changes undone')
call TEqual(s:text(s:left), join(s:disk[1],"\n"), 'unsaved left undone')
call TDone('test_group_route')

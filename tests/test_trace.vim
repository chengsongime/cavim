" Select one actual instance, then follow the elaborated dataflow.
execute 'source' fnameescape(expand('<sfile>:p:h') . '/lib.vim')
set nomore
let s:dir = TCopyFixture('trace')
execute 'edit' fnameescape(s:dir . '/top.sv')
call TTrue(TWaitForServer(), 'server ready')
let s:uri = cavim#lsp#buffer_uri()
for s:i in range(100)
  let s:r = cavim#lsp#execute('lazyverilog.connectInfo', [s:uri, 'lazy'])
  if s:r.ok && type(s:r.result) == v:t_dict && has_key(get(s:r.result, 'modules', {}), 'lane')
    break
  endif
  sleep 100m
endfor
function! s:rows() abort
  return join(map(getloclist(0), 'v:val.text'), "\n")
endfunction
let s:orig = getline(1, '$')
let s:win = win_getid()
call setqflist([{'text': 'keep my project results'}])
call search('w_result')
let s:ignore = &eventignore
let v:errmsg = ''
CvDriver
call TEqual(v:errmsg, '', 'no EditorConfig failure opening anonymous location list')
call TEqual(&eventignore, s:ignore, 'restore event handling before wave commands')
call TEqual(cavim#wave#target('').instance, 'top', 'wave target stays on source after trace')
call TEqual(win_getid(), s:win, 'source stays active')
call TEqual(len(getloclist(0)), 1, 'one direct driver')
call TMatch(s:rows(), 'top.u0.result\[7:0\]', 'output binding')
call TEqual(getloclist(0)[0].lnum, 9, 'jump to port connection')
CvLoad w_result
call TEqual(len(getloclist(0)), 2, 'two direct loads')
call TMatch(s:rows(), 'high\[3:0\]', 'upper bits')
call TMatch(s:rows(), 'low\[3:0\]', 'lower bits')
CvTrace top.w_result
call TEqual(len(getloclist(0)), 3, 'direct in and out')
CvCone top.w_result[5]
let s:t = s:rows()
call TMatch(s:t, 'top.u0.mux\[1\]', 'RHS concat maps bit 5 to bit 1')
call TMatch(s:t, 'top.left\[1\]', 'cross input binding')
call TMatch(s:t, 'top.right\[1\]', 'both mux arms')
call TMatch(s:t, 'assign if sel', 'true condition')
call TMatch(s:t, 'assign if !(sel)', 'false condition')
call TMatch(s:t, 'top.choose', 'control dependency')
call TMatch(s:t, 'top.stage\[1\].*if en \[REG\]', 'register with enable')
call TFalse(s:t =~# 'top\.q\|top\.u1\|top\.low\|top\.mirror', 'no other bits, instances or path across flop')
let s:locs = filter(getloclist(0), 'v:val.text =~# "IN 2"')
call TEqual([fnamemodify(bufname(s:locs[0].bufnr), ':t'), s:locs[0].lnum], ['lane.sv', 8], 'cross-file location')
" An index that is not there is told from a bit without a driver.
call TMatch(execute('CvDriver top.w_result[9]', 'silent!'), "'top.w_result\\[9\\]' is out of range, 'top.w_result' is declared \\[7:0\\]", 'index out of range')
CvReg top.w_result
call TEqual(len(getloclist(0)), 1, 'only first registers')
call TMatch(s:rows(), 'stage.*\[REG\]', 'register endpoint')
CvCone top.loop_a
call TEqual(len(getloclist(0)), 4, 'two edges each way, finite')
call TMatch(s:rows(), '\[seen\]', 'loop marker')
let s:title = getloclist(0, {'title': 1}).title
call TMatch(s:title, 'IN/OUT n = direction, hops from the signal', 'title explains IN/OUT n')
call TMatch(s:title, '\[seen\] listed above, not followed again', 'title explains [seen]')
call TFalse(s:title =~# '\[candidate\] complex', 'no legend for markers the rows do not use')
CvDriver top.sum
call TEqual(len(getloclist(0)), 2, 'two arithmetic candidates')
call TMatch(s:rows(), '\[candidate\]', 'complex expression is conservative')
call TMatch(getloclist(0, {'title': 1}).title, '\[candidate\] complex expression, may not depend', 'title explains [candidate]')
CvDriver top.part[1]
call TMatch(s:rows(), 'top.other\[3\]', 'indexed part select')
CvDriver top.idx
call TFalse(s:rows() =~# 'dynamic_bus\|top.en', 'dynamic LHS index is never driven')
CvLoad top.idx
call TMatch(s:rows(), 'dynamic_bus.*index.*candidate', 'index affects write')
call cursor(1, 1)
call search('other\[2:0\]')
CvLoad
call TMatch(getloclist(0, {'title': 1}).title, 'CvLoad top.other\[2:0\]', 'cursor retains constant slice')
CvDriver top.u0.nosuch
call TMatch(execute('messages'), "Trace: no 'top.u0.nosuch' in the elaborated design; 'top.u0' exists, the next name is wrong",
      \ 'missing signal named')
call TEqual(getloclist(0), [], 'missing: no stale locations')
CvCone top.u9.mux[1]
call TMatch(execute('messages'), "Trace: no 'top.u9.mux' in the elaborated design; 'top' exists", 'missing instance named')
CvLoad top.q
call TEqual(getloclist(0), [], 'clear stale locations when empty')
call TEqual(getqflist()[0].text, 'keep my project results', 'project quickfix preserved')
call TEqual(getline(1, '$'), s:orig, 'read-only')
call TFalse(&modified, 'clean buffer')
call setline(12, '    assign mirror = high;')
doautocmd TextChanged
sleep 500m
CvCone top.w_result[5]
call TMatch(s:rows(), 'top.mirror\[1\]', 'unsaved assignment')
call TEqual(readfile(s:dir . '/top.sv'), s:orig, 'disk unchanged')
lclose
execute 'hide edit' fnameescape(s:dir . '/lane.sv')
call search('mux')
let g:cavim.test_selects = [1]
CvCone
call TEqual(g:cavim.test_selects, [], 'choose repeated module')
call TMatch(s:rows(), 'top.u1.mux', 'second instance')
call TFalse(s:rows() =~# 'top\.u0\.', 'first instance excluded')

" ---- a cone with many rows: the first ones at once, all of them soon after ----------
let s:n = 1500
call writefile(['module WIDE (input logic a, output logic [' . (s:n - 1) . ':0] y);']
      \ + map(range(s:n), '"assign y[" . v:val . "] = a;"') + ['endmodule'], s:dir . '/wide.sv')
call writefile(['wide.sv'], s:dir . '/design.f', 'a')
CvRescan
execute 'edit' fnameescape(s:dir . '/wide.sv')
for s:i in range(100)
  let s:r = cavim#lsp#execute('lazyverilog.signalTrace', [cavim#lsp#buffer_uri(), 'WIDE.a', 'load'])
  if type(s:r.result) == v:t_dict && len(get(s:r.result, 'rows', [])) == s:n | break | endif
  sleep 100m
endfor
CvLoad WIDE.a
let s:first = len(getloclist(0))
call TTrue(s:first > 0 && s:first < s:n, 'shown before all rows are there: ' . s:first)
for s:i in range(200)
  if len(getloclist(0)) == s:n | break | endif
  sleep 10m
endfor
call TEqual(len(getloclist(0)), s:n, 'then all of them')
call TEqual(map(getloclist(0), '[v:val.lnum, v:val.text]'), map(copy(s:r.result.rows), '[v:val.line, v:val.text]'), 'the rows of the full answer, in its order')
CvLoad WIDE.a
CvDriver WIDE.y[3]
sleep 300m
call TEqual(len(getloclist(0)), 1, 'a new list is not filled with the rest of the old one')

" ---- behind many IN rows: where the OUT rows start, and what [candidate] is ----------
call writefile(['module FAN (input logic [11:0] a, output logic y);', '    logic s;']
      \ + ['    assign s = ' . join(map(range(12), '"a[" . v:val . "]"'), ' ^ ') . ';', '    assign y = s;', 'endmodule'], s:dir . '/fan.sv')
call writefile(['module BITS (input logic [15:0] b, output logic y);', '    logic s;', '    always_comb begin', '        s = 1''b0;']
      \ + map(range(12), '"        if (b[" . v:val . "]) s = 1''b1;"') + ['    end', '    assign y = s;', 'endmodule'], s:dir . '/bits.sv')
call writefile(['fan.sv', 'bits.sv'], s:dir . '/design.f', 'a')
CvRescan
for s:i in range(100)
  let s:r = cavim#lsp#execute('lazyverilog.signalTrace', [cavim#lsp#buffer_uri(), 'BITS.s', 'trace'])
  if type(s:r.result) == v:t_dict && len(get(s:r.result, 'rows', [])) > 12 | break | endif
  sleep 100m
endfor
messages clear
CvCone BITS.s
let s:n = match(map(getloclist(0), 'v:val.text'), '^OUT') + 1
call TTrue(s:n > 10, 'many rows before the first OUT: ' . s:n)
call TMatch(getloclist(0, {'title': 1}).title, '^CvCone BITS\.s  (OUT from row ' . s:n . '; ', 'the title says where')
call TMatch(execute('messages'), 'CvCone BITS\.s: OUT from row ' . s:n, 'and the message')
messages clear
CvDriver top.sum
call TMatch(execute('messages'), 'CvDriver top\.sum: \[candidate\] = may not depend on it', 'the message says what [candidate] is')
messages clear
CvDriver top.w_result
call TFalse(execute('messages') =~# 'CvDriver', 'nothing to explain, no message')
lclose
call TDone('test_trace')

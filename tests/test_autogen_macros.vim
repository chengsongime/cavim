" :Inst, AutoInst and AutoWire with macros, interface arrays and packed arrays:
" what they write parses, the user's text stays, nothing is declared twice.
execute 'source' fnameescape(expand('<sfile>:p:h') . '/lib.vim')

" The whole buffer without blanks.
function! s:text() abort
  return substitute(join(getline(1, '$'), "\n"), '[ \t]', '', 'g')
endfunction

" The AutoInst action at line a:lnum; the server offers it once it has the module.
function! s:autoinst(lnum) abort
  for l:i in range(75)
    let l:reply = cavim#lsp#rpc('textDocument/codeAction', {
          \ 'textDocument': {'uri': cavim#lsp#buffer_uri()},
          \ 'range': {'start': {'line': a:lnum - 1, 'character': 4},
          \           'end': {'line': a:lnum - 1, 'character': 4}},
          \ 'context': {'diagnostics': []}}, {'handleError': 0})
    for l:a in get(l:reply, 'result', []) is v:null ? [] : get(l:reply, 'result', [])
      if get(l:a, 'title', '') =~# '^AutoInst'
        return l:a
      endif
    endfor
    sleep 200m
  endfor
  return {}
endfunction

execute 'cd' fnameescape(TCopyFixture('autogen_macros'))
call writefile(['`include "defs.vh"', 'module mem #(', '    parameter DEPTH = `CLOG2(16)', ') (', '    input wire clk', ');', 'endmodule'], 'mem.sv')
call writefile(['mem.sv'], 'design.f', 'a')
edit top.sv
call TTrue(TWaitForServer(), 'server ready')

" ---- AutoInst: overrides, the default with a macro, the empty macro --------
let s:lnum = search('u_kid', 'n')
let s:action = s:autoinst(s:lnum)
call TEqual(get(s:action, 'title', ''), 'AutoInst: expand kid', 'AutoInst offered')
call TTrue(cavim#codeaction#execute(s:action, s:lnum, s:lnum), 'AutoInst applied')
call TMatch(s:text(), 'kid#(\n*\.W(`WORD)\n*)u_kid', 'the override keeps its macro')
call TTrue(s:text() !~# '\.SZ(', 'what the module computes from N is left out')
call TMatch(s:text(), '(\n`TAP(0)\n\.clk(clk),', 'the empty macro stays on its line')

" ---- :Inst ----------------------------------------------------------------
call cursor(line('$') - 1, 1)
Inst kid u_new
call TMatch(s:text(), 'kid#(\n*\.W(8),\n*\.N(4)\n*)u_new(', 'only the parameters one sets')
call cursor(line('$') - 1, 1)
Inst mem u_mem
call TMatch(s:text(), 'mem#(\n*\.DEPTH(`CLOG2(16))\n*)u_mem(', ':Inst writes the macro of a default once')

" A default whose macro this file does not have is not written, and that is said.
call cursor(line('$') - 1, 1)
messages clear
Inst far u_far
call TMatch(s:text(), 'far#(\n*\.B(2)\n*)u_far(', 'only the default that can be written')
call TMatch(execute('messages'), 'default kept for A (`FAR is not defined here)', 'the reason')

" ---- AutoWire: nothing in a file where all is declared --------------------
edit! declared.sv
call cavim#lsp#wait_parsed(bufnr('%'))
let s:before = getline(1, '$')
call cursor(search('u_foo', 'n'), 1)
call TEqual(cavim#codeaction#autowire(), 0, 'an interface array and a net of a macro are declared')
call TEqual(getline(1, '$'), s:before, 'the file is as it was')

" ---- AutoWire: widths -----------------------------------------------------
edit! wires.sv
call cavim#lsp#wait_parsed(bufnr('%'))
call cursor(search('u_kid', 'n'), 1)
let g:cavim.test_confirms = [1]
call TEqual(cavim#codeaction#autowire(), 1, 'AutoWire applied')
unlet g:cavim.test_confirms
call TMatch(s:text(), '\nlogic\[`UP((`WORD))-1:0\]upn;', 'the macros of a range once')
call TMatch(s:text(), '\nlogic\[7:0\]m_data;', 'a port of one element whose bits are used')
call TMatch(s:text(), '\nlogic\[1:0\]\[31:0\]coords;', 'elements, not bits')

call TDone('test_autogen_macros')

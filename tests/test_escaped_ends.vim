" An escaped name (`\reg `) ends at a blank: a comma or bracket written behind one
" has a blank in front of it.  And: what looks for such a name in the text finds it.
execute 'source' fnameescape(expand('<sfile>:p:h') . '/lib.vim')
set nomore hidden noswapfile

call TEqual(map(['m.od', '\m.od', '\m.od ', 'leaf', 'a b', ''], 'cavim#names#given(v:val)'),
      \ ['m.od', 'm.od', 'm.od', 'leaf', '', ''], 'a name as an argument')

let s:dir = TCopyFixture('escaped_ends')
execute 'edit' fnameescape(s:dir . '/top.sv')
call TTrue(TWaitForServer(), 'server ready')
for s:i in range(100)
  if len(cavim#inst#modules()) >= 12 | break | endif
  sleep 100m
endfor
function! s:errors() abort
  call cavim#lsp#wait_parsed(bufnr('%'), 10000)
  return map(filter(copy(lsp#diag#GetDiagsForBuf(bufnr('%'))), 'get(v:val, "severity", 1) == 1'),
        \ 'v:val.range.start.line + 1 . ": " . v:val.message')
endfunction
" The lines from the first one with a:from to the one with a:to.
function! s:part(from, to) abort
  let l:lines = getline(1, '$')
  let l:at = match(l:lines, a:from)
  return l:at < 0 ? [] : map(l:lines[l:at : match(l:lines, a:to, l:at)], 'substitute(v:val, "^\\s*", "", "")')
endfunction
function! s:open(file) abort
  silent! wall
  execute 'edit!' fnameescape(s:dir . '/' . a:file)
  call cavim#lsp#wait_parsed(bufnr('%'), 10000)
endfunction
function! s:said(command, config) abort
  call cavim#config_set(extend({'test_selects': [], 'test_confirms': [], 'test_inputs': []}, a:config))
  messages clear
  execute a:command
  return execute('messages')
endfunction
call TEqual(s:errors(), [], 'the fixture parses')

" ---- :cvupdate: the comma behind a short form at the end ----
call TMatch(s:said('CvUpdate tap', {'test_selects': [1, 0], 'test_confirms': [3, 1, 1]}), '4 instance(s) updated', ':cvupdate')
call TEqual(s:part('tap u_own', ');'), ['tap u_own (', '.clk (clk),', '.\reg ,', '.\d.in  (),', '.late ()', ');'], ':cvupdate: on its own line')
call TEqual(s:part('tap u_note', ');'), ['tap u_note (', '.clk (clk),', '.\reg ,  // the last one', '.\d.in  (),', '.late ()', ');'],
      \ ':cvupdate: with a comment')
call TEqual(s:part('tap u_line', ');'), ['tap u_line (.clk(clk), .\reg , .\d.in (), .late());'], ':cvupdate: on one line')
call TEqual(s:part('tap u_gone', ');'), ['tap u_gone (.clk(clk), .\d.in (), .late(), .\reg );'], ':cvupdate: the one behind it goes')
call TEqual(s:errors(), [], ':cvupdate: it parses')

" ---- :cvupdate: an escaped port beside an `ifdef ----
call TMatch(s:said('CvUpdate cond', {'test_selects': [1, 0], 'test_confirms': [3, 1, 1]}), '1 instance(s) updated', ':cvupdate: beside an `ifdef')
call TEqual(s:part('cond u_cond', ');'), ['cond u_cond (', '.\a.b  (),', '.clk (clk),', ".p   (1'b0)", '`ifdef DFT', ", .\\se[0] (1'b0)", '`endif', ');'],
      \ ':cvupdate: beside an `ifdef: the text')

" The name ends at the end of its line; the `ifdef below is not a part of it.
call TMatch(s:said('CvUpdate tail', {'test_selects': [1, 0], 'test_confirms': [3, 1, 1]}), '1 instance(s) updated', ':cvupdate: `.\reg` in front of the `ifdef')
call TEqual(s:part('tail u_tail', ');'), ['tail u_tail (', '.p   (),', '.clk (clk),', '.\reg', '`ifdef DFT', ", .\\se[0] (1'b0)", '`endif', ');'],
      \ ':cvupdate: `.\reg` in front of the `ifdef: the text')

" ---- :cvupdate, :cvimpact: a module with an escaped name ----
for s:name in ['m.od', '\m.od']
  call TMatch(s:said('CvImpact ' . s:name, {}), 'CvImpact m\.od .*1/1 instances affected', ':cvimpact ' . s:name)
  silent! cclose | silent! lclose
endfor
call TMatch(s:said('CvUpdate \m.od', {'test_selects': [1, 0], 'test_confirms': [3, 1, 1]}), '1 instance(s) updated', ':cvupdate \m.od')
call TEqual(s:part('m.od u_mod', ');'), ['\m.od u_mod (', '.clk (clk),', '.late ()', ');'], ':cvupdate \m.od: the text')
call TMatch(s:said('CvUpdate m.od', {}), 'its 1 instance(s) have all ports', ':cvupdate m.od')
call TMatch(s:said('CvUpdate a b', {}), 'specify a module name', ':cvupdate with two words')
call TEqual(s:errors(), [], ':cvupdate: it parses, too')

" ---- :cvinterface: the type of a net with such a name ----
call search('u_ps')
call cavim#interface#open('u_ps', 'u_pk')
let s:rows = getbufline(cavim#ui#find_buffer('CavimInterface'), 1, '$')
call TMatch(join(s:rows, "\n"), 'logic \+\\reg ', ':cvinterface: a bit')
call TMatch(join(s:rows, "\n"), 'logic \[3:0\] \+\\n\[0\] ', ':cvinterface: a vector')
silent! execute 'bwipeout!' cavim#ui#find_buffer('CavimInterface')

" ---- :cvconnect: the ends of a header ----
call s:open('top.sv')
call search('mid_a u_a')
call TMatch(s:said('CvConnect u_a.u_s.bus_v u_b.u_k.bus_v', {'test_confirms': [1]}), 'Connect: applied', ':cvconnect through headers')
call TEqual(s:errors(), [], ':cvconnect through headers: the top parses')
call s:open('leaf.sv')
call TEqual(s:part('^module mid_a', ');'), ['module mid_a (', 'input  logic clk,', 'output logic \o[0] ,', 'output logic [3:0] s_bus_v', ');'],
      \ ':cvconnect: a header')
call TEqual(s:part('^module mid_b', ');'), ['module mid_b (input logic clk, input logic \i[0] ,', 'input logic [3:0] s_bus_v);'],
      \ ':cvconnect: a header on one line')
call TEqual(s:errors(), [], ':cvconnect through headers: the modules parse')

" ---- :cvconnect: an escaped port at both ends, behind a short form ----
call s:open('top.sv')
call search('module ends')
call TMatch(s:said('CvConnect u_es.reg u_ek.reg', {'test_confirms': [1, 1]}), 'Connect: applied', ':cvconnect: \reg to \reg')
let s:net = matchstr(get(filter(getline(1, '$'), 'v:val =~# "^\\s*logic .*;"'), -1, ''), '\S\+\ze;$')
call TEqual(s:part('src u_es', ');'), ['src u_es (', '.clk (clk),', '.\reg (' . s:net . ')', ');'], ':cvconnect: the source')
call TEqual(s:part('snk u_ek', ');'), ['snk u_ek (', '.clk (clk),', '.\reg (' . s:net . ')', ');'], ':cvconnect: the destination')
call TEqual(s:errors(), [], ':cvconnect: it parses')

" ---- :cvnew tb: a name of its own for each parameter and port ----
call s:open('leaf.sv')
call search('^module both')
call cavim#extras#new_command('tb')
call feedkeys("\<Esc>", 'xt')
call vsnip#deactivate()
call TEqual(expand('%:t'), 'tb_both.sv', ':cvnew tb')
let s:inst = s:part('^both #(', ');')
let s:nets = filter(map(copy(s:inst), 'matchstr(v:val, "(\\s*\\zs\\h\\w*\\ze\\s*)")'), '!empty(v:val)')
call TEqual([len(s:nets), len(uniq(sort(copy(s:nets))))], [6, 6], ':cvnew tb: six names: ' . string(s:inst))
call TTrue(index(s:nets, 'A_1') >= 0, ':cvnew tb: the plain one stays')
call TEqual(s:errors(), [], ':cvnew tb: it parses')
call TDone('test_escaped_ends')

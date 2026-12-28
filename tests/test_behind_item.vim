" cavim#inst#behind_item() took seconds at the end of a module of 5,000 lines: it
" went through every bracket with searchpair() and asked the syntax of each.  It
" gives the lines that way gave, which is kept here to compare with.
execute 'source' fnameescape(expand('<sfile>:p:h') . '/lib.vim')
set nomore hidden

function! s:reference(lnum) abort
  let l:view = winsaveview()
  let l:last = 0
  let l:skip = 'synIDattr(synID(line("."), col("."), 1), "name") =~? "comment\\|string"'
  try
    " Outwards through what is open at the end of the line.
    call cursor(a:lnum, col([a:lnum, '$']))
    let l:flags = getline(a:lnum) =~# '($' ? 'bcW' : 'bW'
    while searchpair('(', '', ')', l:flags, l:skip) > 0
      let l:flags = 'bW'
      let l:open = getcurpos()
      if searchpair('(', '', ')', 'W', l:skip) > 0
        let l:last = search(';', 'cnW')
      endif
      call setpos('.', l:open)
    endwhile
    if l:last > 0
      return l:last
    endif
    call cursor(a:lnum, col([a:lnum, '$']))
    while searchpair('\C\<begin\>', '', '\C\<end\>', 'bW', l:skip) > 0
      let l:open = getcurpos()
      if strpart(getline('.'), 0, col('.') - 1) =~# '\C\<\%(always\w*\|initial\|final\)\>'
        let l:last = searchpair('\C\<begin\>', '', '\C\<end\>', 'nW', l:skip)
      endif
      call setpos('.', l:open)
    endwhile
    return l:last > 0 ? l:last : a:lnum
  finally
    call winrestview(l:view)
  endtry
endfunction

function! s:compare(label, lines) abort
  %delete _
  call setline(1, a:lines)
  syntax sync fromstart
  let l:diff = []
  let l:moved = 0
  for l:lnum in range(1, line('$'))
    let [l:was, l:now] = [s:reference(l:lnum), cavim#inst#behind_item(l:lnum)]
    let l:moved += l:was != l:lnum
    if l:was != l:now
      call add(l:diff, printf('%d: %d, not %d: %s', l:lnum, l:now, l:was, getline(l:lnum)))
    endif
  endfor
  call TEqual(l:diff, [], a:label)
  call TTrue(l:moved > 0, a:label . ': some lines are inside something')
endfunction

let s:item = [
      \ '/* Header (with an open bracket', ' // begin */ wire a_@; /* one', ' */',
      \ 'fifo #(.W (8), .D ((2 + 1) * 4)) u_fifo_@ (', '  .clk (clk), // ( not one', '  .d   ({a, (b[1:0] / 2)}),',
      \ '  /* .q (', '  .r ( */', '  .q   (q_@)', ');',
      \ 'always @(posedge clk or negedge rst_n) begin : p_@', '  if (!rst_n)', '    q <= "begin ( \" // ";', '  else begin',
      \ '    q <= f(a, g(b', '      ));', '    $display("a long (text \', '      begin (of two lines", q);', '  end // begin', 'end',
      \ 'always_comb', '  begin', '    x = (a &', '         b);', '  end',
      \ 'initial begin end', 'generate if (P) begin : g_@', '  assign y = a / (b', '    );', '  always @(*) begin z = 1; end', 'end endgenerate', '']

execute 'edit' fnameescape(TCopyFixture('inst') . '/behind.sv')
let s:text = ['module top (', '  input clk,', '  input [7:0] a', ');'] + s:item + ['endmodule', '']
call s:compare('a module', s:text)
call s:compare('two of them, no last line break', s:text + s:text[: -2])
" As while it is typed: something without its end, and one end too many.
for [s:at, s:line] in [[8, 'fifo u_new ('], [15, 'always @(posedge clk) begin'], [24, 'end'], [14, ');'], [len(s:text), '/* open ('], [12, 'x = (a']]
  call s:compare('with "' . s:line . '" behind line ' . s:at, s:text[: s:at - 1] + [s:line] + s:text[s:at :])
endfor

" Generated lines of 40,000 characters are too long for the patterns that find the
" lines with brackets and strings (error E363).
function! s:lines_behind(lines) abort
  %delete _
  call setline(1, a:lines)
  try
    return map(range(1, line('$')), 'cavim#inst#behind_item(v:val)')
  catch
    return [v:exception]
  endtry
endfunction
let s:long = repeat('((a) & (b)) | ', 3000) . '0'
call TEqual(s:lines_behind(['module top;', 'assign x = ' . s:long . ';', 'fifo u_long (', '  .a (' . s:long . '),', '  .b (b)', ');', 'endmodule']),
      \ [1, 2, 6, 6, 6, 6, 7], 'brackets in a very long line')
call TEqual(s:lines_behind(['module top;', 'assign z = {' . repeat('"a", ', 40000) . '"("};', 'fifo u_long (', '  .b (b)', ');', 'endmodule']),
      \ [1, 2, 5, 5, 5, 6], 'strings in a very long line')

" The time at the end of a big module, as a part of what the old way takes there.
let s:big = ['module top ('] + map(range(400), 'printf("  input [7:0] in_%d,", v:val)') + ['  input clk', ');']
for s:i in range(60)
  let s:big += ['// one more', 'fifo #(.W (8)) u_fifo_' . s:i . ' (', '  .clk (clk),'] + map(range(30), 'printf("  .in_%d (in_%d[7:0]),", v:val, v:val)')
        \ + ['  .q (q[1:0])', ');', 'always @(posedge clk) begin', '  if (en) begin'] + map(range(8), '"    r_" . v:val . " <= d_" . v:val . ";"') + ['  end', 'end', '']
endfor
let s:big += map(copy(s:item), 'substitute(v:val, "@", "x", "g")')
%delete _
call setline(1, s:big + ['endmodule'])
syntax sync fromstart
function! s:ms(what) abort
  let l:start = reltime()
  let l:line = call(a:what, [line('$') - 1])
  return [reltimefloat(reltime(l:start)) * 1000, l:line]
endfunction
let s:new = min(map(range(3), 'float2nr(s:ms("cavim#inst#behind_item")[0] * 1000)')) / 1000.0
let [s:old, s:line] = s:ms(function('s:reference'))
call TEqual(cavim#inst#behind_item(line('$') - 1), s:line, 'the same line')
call TNote(printf('%d lines: %.1f ms, the old way %.0f ms', line('$'), s:new, s:old))
call TTrue(s:new * 10 < s:old, printf('%.1f ms is not a tenth of %.0f ms', s:new, s:old))
call TDone('test_behind_item')

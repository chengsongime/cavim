" :Inst <module> [instance] and a completed module name expand to a
" full AutoInst instance with the cursor on the instance name.
execute 'source' fnameescape(expand('<sfile>:p:h') . '/lib.vim')

let s:dir = TCopyFixture('inst')
execute 'edit' s:dir . '/top.sv'
call TTrue(TWaitForServer(), 'server ready')
sleep 800m

" --- module names for :inst completion ---------------------------------------
let s:mods = []
for s:i in range(20)
  let s:mods = cavim#inst#complete('F', 'Inst F', 6)
  if !empty(s:mods)
    break
  endif
  sleep 300m
endfor
call TEqual(s:mods, ['FIFO'], ':inst completes module names')
call TEqual(cavim#inst#default_name('fifo'), 'U_FIFO', 'default instance name')

" --- :Inst on a blank line ----------------------------------------------------
call cursor(search('^$', 'n'), 1)
Inst FIFO
let s:l = line('.')
call TTrue(getline(s:l) =~# '^FIFO U_FIFO\s*($', 'instance line expanded')
call TEqual(expand('<cword>'), 'U_FIFO', 'cursor on the instance name')
call TTrue(search('^\s*\.i_clk\s*(i_clk\s*),\=$', 'n') > 0, 'i_clk connected')
call TTrue(search('^\s*\.o_data\s*(o_data\s*)$', 'n') > 0, 'o_data connected')
call TTrue(search('^);$', 'n') > s:l, 'closed with );')

" --- :Inst with a name on a non-blank line: goes below -------------------------
call cursor(search('^logic \[7:0\] i_data;', 'n'), 1)
Inst FIFO U_F2
call TEqual(getline(line('.') - 1), 'logic [7:0] i_data;', 'declaration kept above')
call TEqual(expand('<cword>'), 'U_F2', 'cursor on U_F2')
call TEqual(len(filter(getline(1, '$'), 'v:val =~# "^FIFO U_F2\\s*($"')), 1, 'U_F2 expanded')

" --- a completed module name alone on a body line --------------------------------
let s:end = search('^endmodule', 'n')
call append(s:end - 1, 'FIFO')
call cursor(s:end, 5)
call cavim#inst#on_completed({'label': 'FIFO', 'kind': 9,
      \ 'detail': 'module · 4 ports · fifo.sv'}, 'FIFO')
for s:i in range(30)
  if getline(s:end) =~# '^FIFO U_FIFO\s*($'
    break
  endif
  sleep 100m
endfor
call TTrue(getline(s:end) =~# '^FIFO U_FIFO\s*($', 'completion expanded to an instance')
call TEqual(line('.'), s:end, 'cursor on the new instance')
call TEqual(expand('<cword>'), 'U_FIFO', 'cursor on its name')

" Not a module (an interface, a package), or not alone on the line: untouched.
call append(line('$') - 1, 'assign x = FIFO')
let s:l2 = line('$') - 1
call cursor(s:l2, 15)
call cavim#inst#on_completed({'label': 'FIFO', 'kind': 9, 'detail': 'module'}, 'FIFO')
sleep 500m
call TEqual(getline(s:l2), 'assign x = FIFO', 'not alone on its line: left alone')

" Without a name: chosen from a list.
call cursor(s:l2, 1)
call cavim#config_set({'test_selects': ['FIFO']})
CvInst
call TMatch(join(getline(s:l2, '$'), "\n"), 'FIFO U_FIFO', ':CvInst alone: the module chosen')
call deletebufline('%', s:l2 + 1, '$')
call append(s:l2, 'endmodule')

let g:cavim.inst_complete = 0
call setline(s:l2, 'FIFO')
call cursor(s:l2, 4)
call cavim#inst#on_completed({'label': 'FIFO', 'kind': 9, 'detail': 'module'}, 'FIFO')
sleep 500m
call TEqual(getline(s:l2), 'FIFO', 'inst_complete = 0: name only')


" --- the cursor inside a port list, an instance or a procedure: behind it ---------
silent %delete _
call setline(1, ['module TOP (', '    input  logic i_clk, // (', '', '    input  logic i_rst_n', ');', 'logic [7:0] i_data;',
      \ 'SUB #(', '    .W (8)', ') U_SUB (', '    .a (f(i_data)),', '    .b (i_clk)', ');', 'always_ff @(posedge i_clk) begin',
      \ '    if (i_rst_n) begin', '        i_data <= 0;', '    end', 'end', 'for (genvar i = 0; i < 2; i++) begin : g', 'end', 'endmodule'])
let s:text = getline(1, '$')
for [s:at, s:behind] in [[1, 5], [3, 5], [4, 5], [6, 6], [7, 12], [8, 12], [10, 12], [12, 12], [13, 17], [15, 17], [17, 17], [18, 18]]
  silent %delete _
  call setline(1, s:text)
  call cursor(s:at, 1)
  Inst FIFO U_HERE
  call TMatch(getline(s:behind + 1), '^\s*FIFO U_HERE\s*($', 'cursor on line ' . s:at . ': below line ' . s:behind . ', is on ' . search('U_HERE', 'nw'))
endfor
call TDone('test_inst')

" Exported ports go behind the last port, in its columns; with `ifdef in the
" list they stay in front, where the comma is right in every configuration.
execute 'source' fnameescape(expand('<sfile>:p:h') . '/lib.vim')
set nomore hidden noswapfile
let s:dir = TCopyFixture('group_last_port')
execute 'edit' fnameescape(s:dir . '/top.sv')
call TTrue(TWaitForServer(), 'server ready')
let s:before = getline(1, '$')

" The header of module after exporting from inside it.
function! s:export(module) abort
  call cursor(search('^module ' . a:module . '\>', 'nw') + 1, 1)
  if getline('.') !~# '\S'
    normal! k
  endif
  call search('U_SRC', 'W')
  call cavim#config_set({'test_confirms': [1], 'test_selects': []})
  CvConnectExport U_SRC.out sts
  let l:at = search('^module ' . a:module . '\>', 'nw')
  let l:text = getline(l:at, l:at + 8)
  call cavim#config_set({'test_confirms': [1]})
  CvUndo
  call TEqual(getline(1, '$'), s:before, a:module . ': undone')
  return l:text[: match(l:text, '^\s*SRC U_SRC') - 1]
endfunction

call TEqual(s:export('W_ALIGN'), [
      \ 'module W_ALIGN (',
      \ '    // ---- clocks',
      \ '    input  logic         clk,',
      \ '    output logic [31:0]  prdata,  // read data, (all) lanes',
      \ '    input  logic [7:0]   paddr,    // last: (address), bytes',
      \ '    output logic [7:0]   sts_data,',
      \ '    output logic         sts_valid',
      \ ');'], 'behind the last port, names in one column, its comment kept')
call TEqual(s:export('W_ONE'), [
      \ 'module W_ONE (input logic clk, output logic [3:0] y,',
      \ '    output logic [7:0] sts_data,',
      \ '    output logic sts_valid',
      \ ');'], 'a list on one line')
call TEqual(s:export('W_IFDEF')[:3], [
      \ 'module W_IFDEF (',
      \ '    output logic [7:0] sts_data,',
      \ '    output logic sts_valid,',
      \ '    input  logic clk'], '`ifdef in the list: in front')
call TDone('test_group_last_port')

" :cvseq start end [step] copies the line (or range) per number
" and fills {i} / {i:0N}; bad input changes nothing; one u undoes the batch.
execute 'source' fnameescape(expand('<sfile>:p:h') . '/lib.vim')

let s:t = '    FIFO #(.W_DATA(32)) U_FIFO_{i:02} (.o_data(data[{i}]));'
function! s:run(lines, cmd) abort
  enew!
  setlocal filetype=systemverilog
  call setline(1, ['module m;'] + a:lines + ['endmodule'])
  " undo break, as between typed commands
  let &undolevels = &undolevels
  setlocal nomodified
  2
  silent! messages clear
  execute a:cmd
  return getline(1, '$')
endfunction

call TEqual(s:run([s:t], 'CvSeq 0 2')[1:3], [
      \ '    FIFO #(.W_DATA(32)) U_FIFO_00 (.o_data(data[0]));',
      \ '    FIFO #(.W_DATA(32)) U_FIFO_01 (.o_data(data[1]));',
      \ '    FIFO #(.W_DATA(32)) U_FIFO_02 (.o_data(data[2]));'], 'example: 0..2')
call TEqual(getline(5), 'endmodule', 'rest of the file kept')
undo
call TEqual(getline(1, '$'), ['module m;', s:t, 'endmodule'], 'one u undoes the batch')

call TEqual(s:run(['x{i}'], 'CvSeq 0 6 2')[1:-2], ['x0', 'x2', 'x4', 'x6'], 'step landing on end includes it')
call TEqual(s:run(['x{i}'], 'CvSeq 0 7 2')[1:-2], ['x0', 'x2', 'x4', 'x6'], 'step passing end stops before it')
call TEqual(s:run(['x{i}'], 'CvSeq 3 0')[1:-2], ['x3', 'x2', 'x1', 'x0'], 'descending, default step -1')
call TEqual(s:run(['x{i:03}'], 'CvSeq 10 4 -3')[1:-2], ['x010', 'x007', 'x004'], 'descending with step and padding')
call TEqual(s:run(['a{i} b{i:02}', '  c[{i}]'], '2,3CvSeq 1 2')[1:-2],
      \ ['a1 b01', '  c[1]', 'a2 b02', '  c[2]'], 'range template: numbers in step across lines')
call TEqual(s:run(['x{i:02}'], 'CvSeq 99 101')[1:-2], ['x99', 'x100', 'x101'], 'padding is a minimum')
call TEqual(s:run(["8'd{i}", '{j} {i:2} {i}'], '2,3CvSeq 5 5')[1:-2], ["8'd5", '{j} {i:2} 5'],
      \ 'only {i} and {i:0N} replaced; widths and constants kept')
call TEqual(s:run(['{i}'], 'CvSeq -1 1')[1:-2], ['-1', '0', '1'], 'negative numbers')

let s:same = ['module m;', 'x', 'endmodule']
call TEqual(s:run(['x'], 'CvSeq 0 3'), s:same, 'no placeholder: unchanged')
call TMatch(execute('messages'), 'no {i}', 'no placeholder: said why')
call TEqual(s:run(['x{i}'], 'CvSeq 0 3 0'), ['module m;', 'x{i}', 'endmodule'], 'step 0: unchanged')
call TMatch(execute('messages'), 'step must not be 0', 'step 0: said why')
call TEqual(s:run(['x{i}'], 'CvSeq 0 3 -1'), ['module m;', 'x{i}', 'endmodule'], 'wrong direction: unchanged')
call TMatch(execute('messages'), 'does not go from 0 to 3', 'wrong direction: said why')
call TEqual(s:run(['x{i}'], 'CvSeq 0'), ['module m;', 'x{i}', 'endmodule'], 'missing end: unchanged')
call TEqual(s:run(['x{i}'], 'CvSeq a b'), ['module m;', 'x{i}', 'endmodule'], 'not numbers: unchanged')
call TFalse(&modified, 'nothing changed: buffer not modified')

call TDone('test_seq')

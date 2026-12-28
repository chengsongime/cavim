" :Inst completes every module of a project with more than 100 of them.
execute 'source' fnameescape(expand('<sfile>:p:h') . '/lib.vim')

execute 'cd' fnameescape(TCopyFixture('inst_many'))
edit top.sv
call TTrue(TWaitForServer(), 'server ready')
for s:i in range(75)
  let s:all = getcompletion('Inst ', 'cmdline')
  if len(s:all) > 1 | break | endif
  sleep 200m
endfor
call TEqual(len(s:all), 152, 'all modules')
call TEqual(getcompletion('Inst vx_fi', 'cmdline'), ['vx_fifo_queue'], 'one by its first letters')
call TEqual(len(getcompletion('Inst unit_14', 'cmdline')), 10, 'only those that start so')

call cursor(4, 1)
Inst vx_fifo_queue
call TMatch(join(getline(1, '$'), "\n"), 'vx_fifo_queue U_VX_FIFO_QUEUE *(\n *\.clk', 'expanded')

call TDone('test_inst_many')

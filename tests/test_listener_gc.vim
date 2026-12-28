" An edit after Vim was idle: the garbage collector ran in between.  The
" client's buffer listener has to survive it (Vim crashed).
execute 'source' fnameescape(expand('<sfile>:p:h') . '/lib.vim')
let s:dir = TCopyFixture('lint')
call writefile(['module m_top;', '  logic a;', '  logic b;', 'endmodule'], s:dir . '/m_top.sv')
execute 'edit' fnameescape(s:dir . '/m_top.sv')
call TTrue(TWaitForServer(), 'server ready')
sleep 300m
let v:testing = 1
for s:round in range(3)
  call test_garbagecollect_now()
  " Use the memory that was freed, if any was.
  let s:junk = map(range(3000), '[v:val, {"a": v:val}]')
  for s:i in range(50)
    call setline(2, '// edit ' . s:round . ' ' . s:i)
  endfor
  call append(2, '// more')
  call listener_flush()
endfor
let v:testing = 0
call TEqual(getline(2), '// edit 2 49', 'edited, Vim is still here')
" ... and the server has the text: it formats what is in the buffer now.
call setline(2, '     logic   gc_probe;')
Format
call TTrue(search('^ *logic gc_probe;', 'nw') > 0, 'the server got the edits')
call TDone('test_listener_gc')

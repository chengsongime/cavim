" The path above the instance (TB_SENSOR_HUB.U_DUT., 20 characters) is in the title
" of a trace, not twice in each row, where it pushed the condition out of a terminal.
execute 'source' fnameescape(expand('<sfile>:p:h') . '/lib.vim')
set nomore
let s:dir = TCopyFixture('trace_path')
execute 'edit' fnameescape(s:dir . '/hub.sv')
call TTrue(TWaitForServer(), 'server ready')
let s:uri = cavim#lsp#buffer_uri()
for s:i in range(100)
  let s:r = cavim#lsp#execute('lazyverilog.signalTrace', [s:uri, 'TB_SENSOR_HUB.U_DUT.U_SPI_MASTER.cur_st', 'driver'])
  if s:r.ok && type(s:r.result) == v:t_dict && !empty(get(s:r.result, 'rows', [])) | break | endif
  sleep 100m
endfor
CvDriver TB_SENSOR_HUB.U_DUT.U_SPI_MASTER.cur_st
call TEqual(map(getloclist(0), '[v:val.lnum, v:val.text]'), [[8, 'IN 1  U_SPI_MASTER.cur_st <- U_SPI_MASTER.nxt_st  assign [REG]']], 'one short row')
call TMatch(getloclist(0, {'title': 1}).title, '^CvDriver TB_SENSOR_HUB\.U_DUT\.U_SPI_MASTER\.cur_st  (names below U_DUT; IN/OUT', 'where the names are')
CvLoad TB_SENSOR_HUB.U_DUT.start
call TTrue(!empty(filter(getloclist(0), 'v:val.text =~# "TB_SENSOR_HUB\\.U_DUT\\.start -> TB_SENSOR_HUB\\.U_DUT\\.U_SPI_MASTER\\.start"')),
      \ 'the full names where the top is all they share: ' . string(map(getloclist(0), 'v:val.text')))

" Long names, and one of them is above the instance: the others are short all the same.
CvCone TB_SENSOR_HUB.U_DUT.U_SPI_MASTER.start
let s:rows = map(getloclist(0), 'v:val.text')
call TTrue(max(map(copy(s:rows), 'len(v:val)')) <= 100, 'no row runs out of the window: ' . string(s:rows))
call TTrue(match(s:rows, ' start -> nxt_st ') >= 0 && match(s:rows, 'TB_SENSOR_HUB\.U_DUT\.U_SPI_MASTER\.') < 0, 'short below the instance')
call TTrue(match(s:rows, 'TB_SENSOR_HUB\.start') >= 0, 'in full above it: ' . string(s:rows))
call TMatch(getloclist(0, {'title': 1}).title, '(names below U_SPI_MASTER, others in full; IN/OUT', 'and the title says so')

" The line below the list, narrower than the title: the beginning stays.
set columns=70
lopen
redraw
let s:line = join(map(range(1, 70), 'screenstring(win_screenpos(0)[0] + winheight(0), v:val)'), '')
call TMatch(s:line, '^\[Location [^]]*\] CvCone TB_SENSOR_HUB', 'the title keeps its beginning: ' . s:line)
call TDone('test_trace_path')

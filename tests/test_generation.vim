" Use the real LSP plan and pickers, including unsaved repeated edits.
execute 'source' fnameescape(expand('<sfile>:p:h') . '/lib.vim')
let s:dir = TCopyFixture('generation')
execute 'edit' fnameescape(s:dir . '/states.sv')
call TTrue(TWaitForServer(), 'server ready')
sleep 400m
call TTrue(cavim#autoff#available(), 'plan protocol advertised')
let s:uri = cavim#lsp#buffer_uri()
function! s:line(pat) abort
  return search(a:pat, 'nw') - 1
endfunction
function! s:one(pat) abort
  return cavim#codeaction#autoff_preview([s:uri, s:line(a:pat)])
endfunction
let s:before = getline(1, '$')
let s:n = s:line('^state_t nxt_st') + 1
let g:cavim.test_selects = [-1]
call cavim#codeaction#open(s:n, s:n)
call TTrue(index(g:cavim_last_select, 'AutoFF: insert FF assignments') >= 0, 'action on split declaration')
let g:cavim.test_selects = [-1]
call TEqual(s:one('^state_t cur_st'), 0, 'cancel enum selection')
call TEqual(g:cavim_last_select, ['BOOT', 'IDLE', 'SEND'], 'actual enum, declaration order')
let g:cavim.test_selects = [1]
let g:cavim.test_confirms = [0]
call TEqual(s:one('^state_t nxt_st'), 0, 'cancel preview')
call TEqual(getline(1,'$'), s:before, 'cancel left both modules intact')
call TMatch(join(getbufline(cavim#ui#find_buffer('CavimPreview'), 1, '$')), 'cur_st <= #DLY IDLE;', 'preview chosen reset')
let g:cavim.test_selects = [-1]
call TEqual(s:one('^state_t wr_cur_st'), 0, 'conflict with old pattern requires choice')
call TEqual(len(g:cavim_last_select), 2, 'two sources')
call TEqual(getline(1,'$'), s:before, 'no edits before all choices')
let g:cavim.test_selects = [1, 1, 2]
let g:cavim.test_confirms = [1]
call cursor(s:n, 1)
call TEqual(cavim#codeaction#autoff_all_preview([s:uri]), 1, 'all pairs in current module')
let s:after = getline(1,'$')
call TEqual(s:after[0:8], s:before[0:8], 'other module untouched')
for s:stmt in ['cur_st <= #DLY IDLE;', 'cur_st <= #DLY nxt_st;', 'wr_cur_st <= #DLY SEND;',
      \ 'wr_cur_st <= #DLY wr_nxt_st;', "cnt <= #DLY 8'h25;", 'cnt <= #DLY nxt_cnt;',
      \ "saved_en <= #DLY '0;", 'saved_en <= #DLY enable;']
  call TEqual(count(s:after, '        ' . s:stmt), 1, s:stmt)
endfor
call TEqual(count(s:after,'parameter DLY = 0.1;'), 1, 'one DLY')
call TEqual(s:line('size <='), -1, 'mismatched widths excluded')
call TEqual(cavim#codeaction#autoff_all_preview([s:uri, s:line('^state_t cur_st')]), 0, 'immediate repeat')
call TEqual(getline(1,'$'), s:after, 'idempotent')
let g:cavim.test_selects = [1]
let g:cavim.test_inputs = ['RESET; bad']
call TEqual(s:one('^logic .*cur_st, nxt_st;'), 0, 'invalid reset refused')
call TEqual(getline(1,'$'), s:after, 'no injected assignment')
let g:cavim.test_selects = [1]
let g:cavim.test_inputs = ["2'b01"]
let g:cavim.test_confirms = [1]
call TEqual(s:one('^logic .*cur_st, nxt_st;'), 1, 'explicit state encoding')
call TTrue(s:line("cur_st <= #DLY 2'b01") > s:line('posedge aux_clk'), 'selected second always_ff')
call TEqual(s:one('^logic .*cur_st, nxt_st;'), 0, 'no duplicate driver in first block')
if executable('iverilog')
  let s:path = s:dir . '/generated.sv'
  call writefile(getline(1,'$'), s:path)
  let s:out = system('iverilog -g2012 -tnull ' . shellescape(s:path) . ' 2>&1')
  call TEqual(v:shell_error, 0, 'generated SystemVerilog compiles: ' . s:out)
endif
call TDone('test_generation')

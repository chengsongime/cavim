" A module below two tops, written once: the route reaches it in both.  Names
" with the direction behind them, blanks of the neighbours, and what is asked.
execute 'source' fnameescape(expand('<sfile>:p:h') . '/lib.vim')
set nomore hidden noswapfile
let s:dir = TCopyFixture('connect_places')
execute 'edit' fnameescape(s:dir . '/design.sv')
call TTrue(TWaitForServer(), 'server ready')
for s:i in range(150)
  call cavim#index#invalidate()
  let s:gpio = filter(get(cavim#index#get(cavim#lsp#buffer_uri(), ['gpio', 'pad']), 'instances', []), 'v:val.module_name ==# "gpio"')
  if len(s:gpio) == 2
    break
  endif
  sleep 100m
endfor
call TEqual(len(s:gpio), 2, 'gpio: below tb and below chip')
let s:before = getline(1, '$')

function! s:run(at, command, settings) abort
  call cursor(1, 1)
  call search(a:at, 'W')
  call cavim#config_set(extend({'test_selects': [], 'test_confirms': [], 'test_inputs': []}, a:settings))
  let [g:cavim_last_confirm_preview, g:cavim_last_select, g:cavim_last_select_cursor, g:cavim_last_input] = [[], [], -1, {}]
  messages clear
  execute a:command
  return execute('messages')
endfunction

" ── the source is asked for before the destination ───────────────────────
call TMatch(s:run('i_timer', 'CvConnect', {'test_inputs': ['gpio_core']}),
      \ 'Connect: put the cursor on the \.port(\.\.\.) of the source; it is not on a \.port(\.\.\.) connection', 'no source: said')
call TEqual([g:cavim.test_inputs, g:cavim_last_input], [['gpio_core'], {}], 'no source: nothing asked')
call s:run('expired_o (', 'CvConnect', {'test_inputs': ['']})
call TEqual(get(g:cavim_last_input, 'prompt', ''), 'Connect .expired_o to (module, or full path.port): ', 'the prompt names the source')

" ── no free input: the menu starts on the new port ───────────────────────
call s:run('expired_o (', 'CvConnect gpio_core', {'test_selects': [1, -1]})
call TMatch(get(g:cavim_last_select, g:cavim_last_select_cursor, ''), '^+ New port', 'no free input: a new port')

" ── one place of the text, two tops ──────────────────────────────────────
call s:run('expired_o (', 'CvConnect gpio_core', {'test_selects': [1, '+ New port'], 'test_inputs': ['tick_i'], 'test_confirms': [1]})
let s:preview = join(g:cavim_last_confirm_preview, "\n")
call TMatch(s:preview, 'Module gpio changes: 2 instance(s): chip\.i_soc\.i_gpio, tb\.i_soc\.i_gpio', 'both tops are counted')
call TFalse(s:preview =~# 'off the route', 'both tops are reached')
let s:text = join(getline(1, '$'), "\n")
call TMatch(s:text, '\n    \.irq_o ( irq_o ),\n    \.tick_i ( timer_expired_i )\n  );', 'written like its neighbours')
call TMatch(s:text, 'module gpio (\n  input  logic clk_i,\n  output logic irq_o,\n  input  logic timer_expired_i\n', 'an input ends in _i')
call TMatch(s:text, '\n    \.irq_o *(),\n    \.timer_expired_i *( timer_irq )\n  );', 'the level above')
call cavim#config_set({'test_confirms': [1]})
CvUndo
call TEqual(getline(1, '$'), s:before, 'undone')

" ── really at a second place: the warning stays ──────────────────────────
call s:run('expired_o (', 'CvConnect pad_core', {'test_selects': [1, 0, '+ New port'], 'test_inputs': ['tick_i'], 'test_confirms': [0]})
let s:preview = join(g:cavim_last_confirm_preview, "\n")
call TMatch(s:preview, 'pad also changes in 2 instance(s) off the route; the new port stays unconnected there: chip\.i_soc\.i_pad_b, tb\.i_soc\.i_pad_b',
      \ 'the second place is named')
call TEqual(getline(1, '$'), s:before, 'cancelled')

" ── the direction behind the name ────────────────────────────────────────
call TEqual(cavim#connect#base_name('tb.i_soc.i_timer', 'expired_o', 'tb.i_soc.i_gpio', 'tick_i'), 'timer_expired', '_o is no part of the name')
call TEqual(cavim#connect#base_name('tb.u_timer', 'o_expired', 'tb.u_gpio', 'i_tick'), 'timer_expired', 'nor is o_')
call TDone('test_connect_places')

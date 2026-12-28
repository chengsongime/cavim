" Connect names and steps on connect_flow:
" top.u_core.u_fifo (fifo) up through core, down through sys into
" top.u_sys.u_uart (uart).  The wire and the pass-through ports are named
" after the project's own prefixes without asking (w_ nets, o_ / i_ ports,
" no doubled prefix); a name already used in its module is asked; b in the
" preview and < Back in a menu go back to the step before, on the earlier
" choice; what the preview showed is what is written; the same route again
" is recognised as done.
execute 'source' fnameescape(expand('<sfile>:p:h') . '/lib.vim')
set nomore

" ---- the naming rules ------------------------------------------------------------
call TEqual(cavim#connect#base_name('top.u_core.u_fifo', 'o_full', 'top.u_uart', 'i_hold'), 'fifo_full',
      \ 'base: instance short name and the port without o_')
call TEqual(cavim#connect#base_name('top.U_FIFO', 'o_fifo_full', 'top.U_UART', 'i_hold'), 'fifo_full',
      \ 'base: no doubled fifo_')
call TEqual(cavim#connect#base_name('top.U_FIFO', 'fifo', 'top.U_UART', 'i_hold'), 'fifo',
      \ 'base: a port named like the instance stays as it is')
call TEqual(cavim#connect#base_name('top.U_ISP', 'out_data', 'top.U_DMA', 'in_data'), 'isp_data',
      \ 'base: a stream takes the producer group name')
call TEqual(cavim#connect#dir_prefix([{'name': 'o_busy', 'direction': 'output'}], 'output'), 'o_',
      \ 'port prefix o_')
call TEqual(cavim#connect#dir_prefix([{'name': 'O_BUSY', 'direction': 'output'}], 'input'), 'I_',
      \ 'no inputs: mirrored from the outputs')
call TEqual(cavim#connect#dir_prefix([{'name': 'out_valid', 'direction': 'output'},
      \ {'name': 'out_data', 'direction': 'output'}], 'output'), '', 'semantic out_ group: no prefix')
call TEqual(cavim#connect#dir_prefix([{'name': 'o_a', 'direction': 'output'},
      \ {'name': 'b', 'direction': 'output'}, {'name': 'c', 'direction': 'output'}], 'output'), '',
      \ 'a minority prefix is not the rule')
call TEqual(cavim#connect#net_prefix(['  logic w_a;', '  wire [3:0] w_b, w_c;', '  logic x;']), 'w_',
      \ 'net prefix w_')
call TEqual(cavim#connect#net_prefix(['  assign o = i;'], ['  logic s_a;']), 's_',
      \ 'no nets in the root: from the route')

let s:dir = TCopyFixture('connect_flow')
let s:files = ['top.sv', 'core.sv', 'sys.sv', 'fifo.sv', 'uart.sv']
function! s:disk() abort
  let l:out = {}
  for l:f in s:files
    let l:out[l:f] = readfile(s:dir . '/' . l:f)
  endfor
  return l:out
endfunction
let s:orig = s:disk()
function! s:unchanged(tag) abort
  silent! wall
  call TEqual(s:disk(), s:orig, a:tag . ': no file changed')
endfunction
function! s:run(selects, confirms, inputs, from, to) abort
  call cavim#config_set({'test_selects': copy(a:selects), 'test_confirms': copy(a:confirms),
        \ 'test_inputs': copy(a:inputs)})
  let g:cavim_last_confirm_preview = []
  messages clear
  call cavim#connect#start(a:from, a:to)
  return execute('messages')
endfunction

let s:srcs = 'tb.sv top.sv core.sv sys.sv fifo.sv uart.sv'
if executable('iverilog') && executable('vvp')
  let s:sim = 'iverilog -g2012 -s tb -o sim.out ' . s:srcs . ' && vvp -n sim.out'
elseif executable('vcs')
  let s:sim = 'vcs -full64 -sverilog -top tb -Mdir=csrc_flow -o simv_flow ' . s:srcs
        \ . ' > vcs_flow.log 2>&1 && ./simv_flow'
else
  let s:sim = ''
endif

execute 'edit' s:dir . '/top.sv'
call TTrue(TWaitForServer(), 'server ready')
for s:i in range(200)
  let s:r = cavim#lsp#execute('lazyverilog.connectInfo', [cavim#lsp#buffer_uri(), 'lazy'])
  let s:mods = s:r.ok && type(s:r.result) == v:t_dict ? get(s:r.result, 'modules', {}) : {}
  if len(filter(['top', 'core', 'sys', 'fifo', 'uart'], 'has_key(s:mods, v:val)')) == 5
    break
  endif
  sleep 100m
endfor

" ---- recommended names: nothing asked ----------------------------------------------
call s:run(['o_full', 'i_hold'], [0], ['untouched'], 'fifo', 'uart')
let s:pv = join(g:cavim_last_confirm_preview, "\n")
call TEqual(g:cavim.test_inputs, ['untouched'], 'no name asked')
call TMatch(s:pv, '^Connect top\.u_core\.u_fifo\.o_full -> top\.u_sys\.u_uart\.i_hold   wire logic w_fifo_full at top',
      \ 'wire w_fifo_full at the common root')
call TMatch(s:pv, 'add output .*\<o_fifo_full to core', "core's new output follows its o_ ports")
call TMatch(s:pv, 'add input .*\<i_fifo_full to sys', "sys's new input follows its i_ ports")
call TMatch(s:pv, '\[b\] Back', 'the preview offers b')
call s:unchanged('preview cancelled')

" ---- < Back in a menu: the step before, on the earlier choice -----------------------
call s:run(['o_full', '< Back', -1], [], [], 'fifo', 'uart')
call TEqual(g:cavim_last_select_prompt, 'Source output port of top.u_core.u_fifo:', 'back to the source port')
call TEqual(g:cavim_last_select[g:cavim_last_select_cursor], 'o_full  output  1b  connected w_full',
      \ 'on the port picked before')
call TTrue(index(g:cavim_last_select, '< Back') < 0, 'the first step has no Back')
call s:unchanged('back from a menu')

" ---- a name already used is asked ---------------------------------------------------
" top already has w_fifo_empty: nothing typed cancels.
call TMatch(s:run(['o_empty', 'i_hold'], [], [''], 'fifo', 'uart'), 'Connect cancelled', 'conflict: cancelled')
call TEqual(g:cavim_last_input, {'prompt': "'w_fifo_empty' is already used in top. Wire at top: ",
      \ 'default': 'w_fifo_empty_2'}, 'conflict: asked with a free name offered')
call s:unchanged('conflict cancelled')
call s:run(['o_empty', 'i_hold'], [0], ['w_fifo_empty_2'], 'fifo', 'uart')
call TMatch(join(g:cavim_last_confirm_preview, "\n"), 'wire logic w_fifo_empty_2 at top', 'conflict: the new name used')
call TMatch(join(g:cavim_last_confirm_preview, "\n"), 'add output .*\<o_fifo_empty to core',
      \ 'conflict: the other names still recommended')
call s:unchanged('conflict, preview cancelled')

" ---- b in the preview: back to the input, pick another, apply -----------------------
" i_alt first (replace its 1'b0), b; then i_hold, d for the diff, apply.
call s:run(['o_full', 'i_alt', 'i_hold'], [1, 4, 3, 1], [], 'fifo', 'uart')
call TEqual([g:cavim.test_selects, g:cavim.test_confirms], [[], []], 'b: all answers used')
call TEqual(g:cavim_last_select[g:cavim_last_select_cursor],
      \ "i_alt  input  1b  tied 1'b0", 'b: the input menu again, on the earlier choice')
call TMatch(execute('messages'), 'Connect: applied', 'b: applied')
let s:diff = g:cavim_last_confirm_preview
call TMatch(s:diff[0], '-> top\.u_sys\.u_uart\.i_hold ', 'b: the preview is of the new choice')
silent! wall
let s:after = s:disk()
" Every line the diff adds is in its file, and nothing else changed.
let s:file = ''
let s:added = 0
for s:l in s:diff
  if s:l =~# '^== '
    let s:file = fnamemodify(matchstr(s:l, '^== \zs.*'), ':t')
  elseif s:l =~# '^   +[^+]'
    let s:added += 1
    call TTrue(index(s:after[s:file], s:l[4:]) >= 0, 'b: written as previewed in ' . s:file . ': ' . s:l[4:])
  endif
endfor
call TTrue(s:added >= 4, 'b: the diff adds lines (' . s:added . ')')
call TEqual(s:after['fifo.sv'], s:orig['fifo.sv'], 'b: fifo unchanged')
call TEqual(s:after['uart.sv'], s:orig['uart.sv'], 'b: uart unchanged')
call TMatch(join(s:after['sys.sv'], "\n"), "\\.i_alt\\s*(1'b0)", "b: i_alt keeps 1'b0")
call TMatch(join(s:after['sys.sv'], "\n"), '\.i_hold\s*(i_fifo_full)', 'b: i_hold fed through sys')
call TMatch(join(s:after['core.sv'], "\n"), 'assign o_fifo_full = w_full;', 'b: core taps w_full')
if s:sim ==# ''
  call TNote('simulation SKIPPED (no iverilog or vcs)')
else
  let s:out = system(printf('cd %s && %s 2>&1', shellescape(s:dir), s:sim))
  call TEqual(v:shell_error, 0, 'simulates with ' . matchstr(s:sim, '^\S\+') . ' (' . s:out . ')')
  call TEqual(filter(split(s:out, "\n"), 'v:val =~# "^SIM "'), ['SIM o_busy=0 o_tx=1', 'SIM o_busy=1 o_tx=0'],
        \ 'o_busy unchanged, o_tx now follows the fifo')
endif

" ---- the same route again: done, nothing asked --------------------------------------
call TMatch(s:run(['o_full', 'i_hold'], [1, 1], ['untouched'], 'fifo', 'uart'),
      \ 'Connect: already connected that way; nothing to change', 'again: recognised as done')
call TEqual([g:cavim.test_confirms, g:cavim.test_inputs], [[1, 1], ['untouched']],
      \ 'again: the taken names were not asked')
silent! wall
call TEqual(s:disk(), s:after, 'again: no file changed')

call TDone('test_connect_flow')

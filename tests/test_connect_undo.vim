" Connect preview by file, diff, renaming from the preview, and
" :ConnectUndo on the connect_keep design
" (fifo.o_full -> uart.i_hold through core's new output port).
execute 'source' fnameescape(expand('<sfile>:p:h') . '/lib.vim')
" Many multi-line messages in a row: keep Vim's -- More -- pager (which
" would wait for a key on the headless screen) out of the way.
set nomore

let s:dir = TCopyFixture('connect_keep')
let s:files = ['top.sv', 'core.sv', 'fifo.sv', 'uart.sv']
function! s:disk() abort
  let l:out = {}
  for l:f in s:files
    let l:out[l:f] = readfile(s:dir . '/' . l:f)
  endfor
  return l:out
endfunction
let s:orig = s:disk()

execute 'edit' s:dir . '/top.sv'
call TTrue(TWaitForServer(), 'server ready')
for s:i in range(200)
  let s:r = cavim#lsp#execute('lazyverilog.connectInfo', [cavim#lsp#buffer_uri(), 'lazy'])
  let s:mods = s:r.ok && type(s:r.result) == v:t_dict ? get(s:r.result, 'modules', {}) : {}
  if len(filter(['top', 'core', 'fifo', 'uart'], 'has_key(s:mods, v:val)')) == 4
    break
  endif
  sleep 100m
endfor
" Ports picked by name; w_fifo_full and o_fifo_full are recommended.
let s:inputs = []

" ---- preview by file (cancel at the preview) ----------------------------------
" confirms: replace i_hold's 1'b0, cancel (0).
call cavim#config_set({'test_selects': ['o_full', 'i_hold'], 'test_confirms': [1, 0],
      \ 'test_inputs': copy(s:inputs)})
call cavim#connect#start('fifo', 'uart')
call TEqual(g:cavim.test_confirms, [], 'summary: all answers used')
let s:pv = join(get(g:, 'cavim_last_confirm_preview', []), "\n")
call TMatch(s:pv, '^Connect top\.u_core\.u_fifo\.o_full -> top\.u_uart\.i_hold   wire logic w_fifo_full at top',
      \ 'title: full route, wire, common root')
" top.sv is the current buffer, so no file of the edit is saved.
call TMatch(s:pv, '\n== \S*/core\.sv   \[saved, change stays unsaved in its buffer\]\n', 'core.sv group, its state')
call TMatch(s:pv, '\n== \S*/top\.sv   \[saved, change stays unsaved in its buffer\]\n', 'top.sv group (current buffer)')
call TMatch(s:pv, 'Module core changes: 1 instance(s): top\.u_core', 'affected instances')
call TTrue(s:pv !~# ':0\>\|L0\>', 'no line 0 anywhere')
call TMatch(s:pv, '\n   L\d\+ \+add output .*o_fifo_full to core', 'port addition with its line')
call TMatch(s:pv, '\[y\] Apply    \[e\] Edit names    \[d\] Diff    \[b\] Back    \[n / Esc / q\] Cancel', 'key guide')

" ---- d: the real diff, then cancel ----------------------------------------------
" confirms: replace, Diff (3), cancel (0).
call cavim#config_set({'test_selects': ['o_full', 'i_hold'], 'test_confirms': [1, 3, 0],
      \ 'test_inputs': copy(s:inputs)})
messages clear
call cavim#connect#start('fifo', 'uart')
call TEqual(g:cavim.test_confirms, [], 'diff: all answers used')
let s:df = join(get(g:, 'cavim_last_confirm_preview', []), "\n")
call TMatch(s:df, '\n== \S*/core\.sv\n   @@ ', 'diff view per file')
call TMatch(s:df, '\n   +\s*assign o_fifo_full = w_full;', 'diff shows the tap')
call TMatch(s:df, '\n   -\s*\.i_hold\s*(1''b0)', "diff shows i_hold's old value")
call TMatch(execute('messages'), 'Connect cancelled', 'cancelled after the diff')
silent! wall
call TEqual(s:disk(), s:orig, 'cancel: no file changed')
call TFalse(&modified, 'cancel: top buffer unchanged')

" ---- e: back to the names (offered as typed), then apply -------------------------
" confirms: replace, Edit names (2), replace (new wire), Apply (1).
call cavim#config_set({'test_selects': ['o_full', 'i_hold'], 'test_confirms': [1, 2, 1, 1],
      \ 'test_inputs': copy(s:inputs) + ['w_hold', 'o_hold']})
messages clear
call cavim#connect#start('fifo', 'uart')
call TEqual([g:cavim.test_confirms, g:cavim.test_inputs], [[], []], 'all answers used')
call TEqual(get(g:, 'cavim_last_input', {}), {'prompt': 'Output port on top.u_core: ', 'default': 'o_fifo_full'},
      \ 'renaming offers the name typed before')
call TMatch(execute('messages'), 'Connect: applied (:CvUndo undoes it in every file)', 'applied')
let s:top = join(getline(1, '$'), "\n")
call TEqual(s:disk(), s:orig, 'applied: no file written while top.sv stays unsaved')
call TTrue(getbufvar(bufnr(s:dir . '/core.sv'), '&modified'), 'core.sv change is in its buffer')
let s:core = join(getbufline(bufnr(s:dir . '/core.sv'), 1, '$'), "\n")
call TMatch(s:top, '\.i_hold\s*(w_hold)', 'new wire name used')
call TMatch(s:core, 'assign o_hold = w_full;', 'new port name used')
call TTrue(s:top . s:core !~# 'fifo_full', 'first names not used')
call TEqual(len(cavim#connect#last().files), 2, 'undo record: two files')

" ---- :ConnectUndo puts both buffers back -----------------------------------------
call cavim#config_set({'test_confirms': [1]})
messages clear
ConnectUndo
call TMatch(execute('messages'), 'CvUndo: undid top\.u_core\.u_fifo\.o_full -> top\.u_uart\.i_hold', 'undone')
call TEqual(getbufline(bufnr(s:dir . '/core.sv'), 1, '$'), s:orig['core.sv'], 'core.sv buffer back')
call TEqual(s:disk(), s:orig, 'undone: disk untouched')
call TEqual(getline(1, '$'), s:orig['top.sv'], 'top.sv buffer back')
messages clear
ConnectUndo
call TMatch(execute('messages'), 'CvUndo: nothing to undo', 'nothing left to undo')

" ---- a file changed after the Connect: nothing is undone -------------------------
call cavim#config_set({'test_selects': ['o_full', 'i_hold'], 'test_confirms': [1, 1],
      \ 'test_inputs': copy(s:inputs)})
call cavim#connect#start('fifo', 'uart')
let s:after = s:disk()
let s:top_after = getline(1, '$')
let s:cb = bufnr(s:dir . '/core.sv')
call TTrue(s:cb > 0 && bufloaded(s:cb), 'core.sv is loaded (changed by the Connect)')
call appendbufline(s:cb, '$', '// edited after the Connect')
call cavim#config_set({'test_confirms': [1]})
messages clear
ConnectUndo
call TMatch(execute('messages'), 'CvUndo: nothing undone; these files changed since the Connect:\_.*core\.sv: buffer changed since the Connect',
      \ 'conflict reported')
call TEqual(g:cavim.test_confirms, [1], 'not even asked')
call TEqual(getline(1, '$'), s:top_after, 'conflict: top buffer untouched')
call TEqual(s:disk(), s:after, 'conflict: no file touched')

" Take the edit back: now the undo goes through, core.sv loaded or not.
call deletebufline(s:cb, '$')
ConnectUndo
call TEqual(getbufline(s:cb, 1, '$'), s:orig['core.sv'], 'undo with core.sv loaded')

" ---- the user's own unsaved edit before the Connect survives the undo -------------
call append(0, '// my unsaved note')
let s:mine = getline(1, '$')
call cavim#config_set({'test_selects': ['o_full', 'i_hold'], 'test_confirms': [1, 1],
      \ 'test_inputs': copy(s:inputs)})
call cavim#connect#start('fifo', 'uart')
call TMatch(join(getline(1, '$'), "\n"), '\.i_hold\s*(w_fifo_full)', 'applied over the unsaved note')
call cavim#config_set({'test_confirms': [1]})
ConnectUndo
call TEqual(getline(1, '$'), s:mine, 'undo keeps the unsaved note')
call TTrue(&modified, 'and leaves it unsaved')

call TDone('test_connect_undo')

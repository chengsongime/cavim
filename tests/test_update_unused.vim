" CvUpdate where the elaborated design does not have the instances: modules of a
" library that nobody instantiates, a top whose parameter has no value, a
" default that calls $fatal in a function.  Their text is updated all the same.
" What is switched off beside an instance in use is left alone and named, and
" when there is nothing to do the message says why.
execute 'source' fnameescape(expand('<sfile>:p:h') . '/lib.vim')
set nomore hidden
let s:d = TCopyFixture('update_unused')
let s:leaves = s:d . '/leaves.sv'
execute 'edit' fnameescape(s:leaves)
call TTrue(TWaitForServer(), 'server ready')
call cavim#lsp#wait_parsed(bufnr('%'), 10000)
" A new port for every module but leaf_done.
for s:n in range(line('$'), 1, -1)
  if getline(s:n) =~# '^module' && getline(s:n) !~# 'leaf_done'
    call setline(s:n, substitute(getline(s:n), '(input logic clk', '&, input logic flush', ''))
  endif
endfor
silent write
call cavim#lsp#wait_parsed(bufnr('%'), 10000)

function! s:update(module, confirms) abort
  messages clear
  let g:cavim_last_confirm_preview = []
  call cavim#config_set({'test_selects': [1, 0], 'test_confirms': a:confirms})
  execute 'CvUpdate' a:module
  return execute('messages')
endfunction
function! s:preview() abort
  return join(g:cavim_last_confirm_preview, "\n")
endfunction
" The ports of an instance, as written.
function! s:ports(file, inst) abort
  let l:text = join(readfile(s:d . '/' . a:file), ' ')
  return map(split(matchstr(l:text, '\<' . a:inst . ' (.\{-});'), '\.\ze\w')[1:], 'matchstr(v:val, "^\\w*")')
endfunction

" A parameter without a value: nothing below it is elaborated.
call TMatch(s:update('leaf_core', [1, 1]), '1 instance(s) updated', 'no top: updated')
call TMatch(s:preview(), 'note: 1 instance(s) taken from the text, not elaborated: below no top whose parameters are known', 'no top: the preview says so')
call TEqual(s:ports('lib.sv', 'u_core'), ['clk', 'q', 'flush'], 'no top: the text has the port')
call TMatch(s:update('leaf_core', []), 'no automatic changes for leaf_core: its 1 instance(s) have all ports', 'no top: and that was all')

" $fatal in a function that the default of a parameter calls: both branches.
call TMatch(s:update('leaf_sized', [1, 1]), '2 instance(s) updated', 'fatal default: updated')
call TEqual([s:ports('lib.sv', 'u_many'), s:ports('lib.sv', 'u_one')], repeat([['clk', 'q', 'flush']], 2), 'fatal default: both branches')

" Switched off, and there is no other.
call TMatch(s:update('leaf_off', [1, 1]), '1 instance(s) updated', 'off: updated')
call TMatch(s:preview(), 'taken from the text, not elaborated: in a generate branch that is off', 'off: the preview says so')
call TEqual(s:ports('chip.sv', 'u_off'), ['clk', 'q', 'flush'], 'off: the text has the port')
" CvImpact names the place too, and jumps there.
messages clear
CvImpact leaf_off
call TMatch(execute('messages'), 'CvImpact leaf_off \[current\] 0/0 instances affected, 1 not elaborated (in a generate branch that is off, or below one)', 'off: the report says why')
call TEqual(map(getloclist(0), '[fnamemodify(bufname(v:val.bufnr), ":t"), v:val.lnum == match(readfile(s:d . "/chip.sv"), "u_off") + 1, v:val.text]'),
      \ [['chip.sv', 1, 'chip.g_on.u_off  NOT ELABORATED  in a generate branch that is off, or below one']], 'off: and where')
lclose
messages clear
CvImpact leaf_mix
call TMatch(execute('messages'), '1/1 instances affected\%(\n\|$\)', 'beside one in use: as before')
lclose

" Switched off beside one in use.
let s:said = s:update('leaf_mix', [1, 1])
call TMatch(s:said, '1 instance(s) updated', 'beside: updated')
call TMatch(s:said, '2 instance(s) not updated, switched off: \S*chip\.sv:\d\+ and 1 more', 'beside: the last message counts the others')
call TMatch(s:preview(), 'note: not updated, in a generate branch that is off, or below one: .*chip.sv:\d\+  chip.g_on.u_mix_off', 'beside: the branch is named')
call TMatch(s:preview(), 'note: not updated, in text that an `ifdef switches off: .*chip.sv:\d\+  u_mix_fpga', 'beside: the `ifdef is named')
call TEqual(s:ports('chip.sv', 'u_mix'), ['clk', 'q', 'flush'], 'beside: the one in use has the port')
call TEqual([s:ports('chip.sv', 'u_mix_off'), s:ports('chip.sv', 'u_mix_fpga')], repeat([['clk', 'q']], 2), 'beside: the others do not')
let s:said = s:update('leaf_mix', [])
call TMatch(s:said, 'no automatic changes for leaf_mix', 'beside: nothing more to do')
call TMatch(s:said, 'not updated, in text that an `ifdef switches off: .*u_mix_fpga', 'beside: but these are left')

" The names of the parameters are not needed for a port.
call TMatch(s:update('leaf_param', [1, 1]), '1 instance(s) updated', 'parameters by position: updated')
call TEqual(s:ports('chip.sv', 'u_param'), ['clk', 'q', 'flush'], 'parameters by position: the port')
call TMatch(join(readfile(s:d . '/chip.sv'), ' '), 'leaf_param #(4, 2) u_param', 'parameters by position: as they were')

call TMatch(s:update('leaf_wild', [1, 1]), '1 instance(s) updated', '.* without a signal for the port')
call TMatch(join(readfile(s:d . '/lib.sv'), "\n"), 'leaf_wild u_wild (\.\*, \.flush());', '.* without a signal: the port beside it')
call TMatch(s:update('leaf_none', []), 'no automatic changes for leaf_none: no file of the project has an instance of it', 'no instance')
call TMatch(s:update('leaf_done', []), 'no automatic changes for leaf_done: its 1 instance(s) have all ports', 'nothing missing')
call TDone('test_update_unused')

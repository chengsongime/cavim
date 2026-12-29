" :CvImpact and :CvUpdate on a module with thousands of instances: the server
" describes instances that are alike once (Vim compared 6976 clock gates one by
" one, 11 s).  The lists and the edits are those of the long form, which an
" older server still gives.
execute 'source' fnameescape(expand('<sfile>:p:h') . '/lib.vim')
set nomore hidden
let s:dir = TCopyFixture('impact_groups')
let s:fifo = s:dir . '/fifo.sv'
execute 'edit' fnameescape(s:fifo)
call TTrue(TWaitForServer(), 'server ready')
sleep 700m

let g:asked = []
let s:lsp = tempname() . '/autoload/cavim'
call mkdir(s:lsp, 'p')
function! s:server(old) abort
  call writefile(['function! cavim#lsp#execute(command, args) abort',
        \ '  let l:args = ' . (a:old ? 'a:command =~# "interfaceImpact" ? a:args[:2] : a:args' : 'a:args'),
        \ '  let l:r = cavim#lsp#rpc("workspace/executeCommand", {"command": a:command, "arguments": l:args})',
        \ '  let l:r = has_key(l:r, "error") ? {"ok": 0, "error": l:r.error.message} : {"ok": 1, "result": l:r.result}',
        \ '  if a:command =~# "instanceUpdates" && len(a:args) % 2 && ' . a:old,
        \ '    let l:r = {"ok": 1, "result": {"error": "invalid update snapshot"}}',
        \ '  endif',
        \ '  if a:command =~# "interfaceImpact\\|instanceUpdates"',
        \ '    call add(g:asked, l:r)',
        \ '  endif',
        \ '  return l:r',
        \ 'endfunction'], s:lsp . '/lsp.vim')
  execute 'source' fnameescape(s:lsp . '/lsp.vim')
endfunction

function! s:result(cmd) abort
  let g:asked = []
  let g:cavim_last_select = []
  let g:cavim_last_confirm_preview = []
  call cavim#config_set({'test_selects': [1, 0], 'test_confirms': [2]})
  call setloclist(0, [], 'f')
  messages clear
  execute a:cmd
  let l:list = [map(getloclist(0), '[bufname(v:val.bufnr), v:val.lnum, v:val.text]'),
        \ getloclist(0, {'context': 1, 'title': 1})]
  lclose
  return [l:list, g:cavim_last_select, split(execute('messages'), "\n"), g:cavim_last_confirm_preview]
endfunction
function! s:run() abort
  let l:out = []
  call add(l:out, s:result('CvImpact! FIFO'))
  call setline(2, '    parameter int WIDTH = 12,')
  call add(l:out, s:result('CvImpact FIFO'))
  call setline(6, '    output logic wr_valid,')
  call setline(7, '    input logic flush,')
  call add(l:out, s:result('CvImpact FIFO'))
  call add(l:out, s:result('CvUpdate FIFO'))
  silent undo
  while &modified | silent undo | endwhile
  return l:out
endfunction

call s:server(0)
let s:new = s:run()
call TEqual(len(filter(copy(g:asked), 'has_key(get(v:val.result, "current", {}), "groups")')), len(g:asked), 'answers in groups')
let s:groups = get(g:asked[0].result.current, 'groups', [])
call TEqual(map(copy(s:groups), 'v:val.paths'), [['TOP.U_LANE0.U_A', 'TOP.U_LANE1.U_A'],
      \ ['TOP.U_LANE0.U_B', 'TOP.U_LANE1.U_B'], ['TOP.bank[0].U_FIFO'], ['TOP.bank[1].U_FIFO'], ['TOP.bank[2].U_FIFO']],
      \ 'the copies in the two lanes described once')
call TEqual(map(copy(s:new), 'len(v:val[0][0]) > 0'), [0, 1, 1, 0], 'differences found')
call TMatch(join(s:new[3][3]), 'TOP.U_LANE1.U_A.*flush', 'update previewed')
call TEqual(len(s:new[2][0][1].context.affected), 7, 'every instance')
call TTrue(len(s:new[3][1]) > 3, 'sites to update offered')

call s:server(1)
let s:old = s:run()
for s:i in range(4)
  call TEqual(s:new[s:i], s:old[s:i], 'step ' . s:i . ' as from the long form')
endfor
call TDone('test_impact_groups')

" :CvMacro on branches written on one line: only the one the cursor is in.
execute 'source' fnameescape(expand('<sfile>:p:h') . '/lib.vim')
set nomore columns=180
execute 'edit' fnameescape(TCopyFixture('preproc_line') . '/one.sv')
call TTrue(TWaitForServer(), 'server ready')
function! s:at(line, pattern) abort
  call cursor(a:line, match(getline(a:line), a:pattern) + 1)
  let l:id = cavim#preproc#show(0)
  let l:text = l:id > 1 ? getbufline(winbufnr(l:id), 1, '$') : []
  call popup_clear()
  return filter(l:text, 'v:val =~# "ctive: "')
endfunction
call TEqual(s:at(2, 'o = 1'), ['Active: `ifdef FLX'], 'the first branch')
call TEqual(s:at(2, 'o = 2'), ['Inactive: `elsif ALT (after `ifdef FLX)'], 'the second')
call TEqual(len(s:at(2, 'o = 0')), 1, 'the last')
call TMatch(s:at(2, 'o = 0')[0], 'Inactive: `else', 'the last: its own')
call TMatch(s:at(2, '`else')[0], 'Inactive: `else', 'on the directive')
call TEqual(s:at(3, '`ifdef'), ['Active: `ifdef FLX'], 'on a directive with its own line')
call TEqual(s:at(4, 'p'), ['Active: `ifdef FLX'], 'below it')

" What is inactive is dimmed, also with a server that sends only the branches
" (as older ones do), and what an undo brings back goes with the next answer.
function! s:dimmed() abort
  return map(prop_list(1, {'end_lnum': -1, 'types': ['CavimInactive']}), '[v:val.lnum, v:val.col, v:val.length]')
endfunction
call s:at(2, 'o = 1')
let s:want = s:dimmed()
call TTrue(!empty(s:want), 'something is inactive')
let s:view = cavim#lsp#execute('lazyverilog.preprocessorView', [cavim#lsp#buffer_uri(), 1, join(getline(1, '$'), "\n") . "\n"])
call TTrue(has_key(s:view.result, 'spans'), 'this server has spans')
unlet s:view.result.spans
function! cavim#lsp#execute(...) abort
  return deepcopy(s:view)
endfunction
call prop_remove({'type': 'CavimInactive', 'all': 1})
call TEqual(s:at(2, 'o = 1'), ['Active: `ifdef FLX'], 'the branch, from an older server')
call TEqual(s:dimmed(), s:want, 'and the same is dimmed')
call TDone('test_preproc_line')

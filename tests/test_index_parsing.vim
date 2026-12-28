" An index answer given while a file is still being parsed lacks that file's
" modules.  It must not be kept: asking again has to reach the server.
execute 'source' fnameescape(expand('<sfile>:p:h') . '/lib.vim')
call cavim#index#invalidate()
call cavim#lsp#server()
let s:answers = [
      \ {'complete': v:false, 'parsing': v:true, 'instances': [], 'roots': []},
      \ {'complete': v:true, 'instances': [], 'roots': [{'module_name': 'TOP', 'file_uri': 'file:///x/top.sv'}]}]
function! cavim#lsp#execute(...) abort
  return {'ok': 1, 'result': remove(s:answers, 0)}
endfunction
let s:uri = 'file:///x/top.sv'
call TFalse(cavim#index#get(s:uri, ['TOP']).complete, 'still parsing: incomplete')
let s:idx = cavim#index#get(s:uri, ['TOP'])
call TTrue(s:idx.complete, 'asked again')
call TEqual(cavim#index#get(s:uri, ['TOP']), s:idx, 'the complete answer is kept')
call TEqual(s:answers, [], 'two requests')
call TDone('test_index_parsing')

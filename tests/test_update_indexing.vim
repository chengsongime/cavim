" :CvUpdate while the server still reads the project: where the module stands is not known
" then, and with it what it has under `ifdef.  It waits for that; a connection of such a
" port is not taken for a stale one.  (Seen on a disk that hung for some seconds.)
execute 'source' fnameescape(expand('<sfile>:p:h') . '/lib.vim')
set nomore hidden noswapfile
let s:dir = TCopyFixture('port_ifdef')
call writefile(map(readfile(s:dir . '/lazyverilog.toml'), 'v:val =~# "^define" ? "define = []" : v:val'), s:dir . '/lazyverilog.toml')
execute 'edit' fnameescape(s:dir . '/top.sv')
call TTrue(TWaitForServer(), 'server ready')
for s:i in range(200)
  if index(cavim#inst#modules(), 'errcnt') >= 0
    break
  endif
  sleep 50m
endfor

" The answers of a server that has not read errcnt.sv yet, for the next g:late questions.
" (An autoload function can only be defined in a file with its name.)
let g:late = 0
let g:Rpc = funcref('cavim#lsp#rpc')
let g:Execute = funcref('cavim#lsp#execute')
call mkdir(s:dir . '/autoload/cavim', 'p')
call writefile([
      \ 'function! cavim#lsp#rpc(method, ...) abort',
      \ '  return a:method ==# ''workspace/symbol'' && g:late > 0 ? {''result'': []} : call(g:Rpc, [a:method] + a:000)',
      \ 'endfunction',
      \ 'function! cavim#lsp#execute(command, ...) abort',
      \ '  if a:command ==# ''lazyverilog.moduleAbsent'' && g:late > 0',
      \ '    let g:late -= 1',
      \ '    return {''ok'': 1, ''result'': {''reason'': ''the project is still being indexed; try again in a moment''}, ''error'': ''''}',
      \ '  endif',
      \ '  return call(g:Execute, [a:command] + a:000)',
      \ 'endfunction',
      \ ], s:dir . '/autoload/cavim/lsp.vim')
execute 'source' fnameescape(s:dir . '/autoload/cavim/lsp.vim')

function! s:update() abort
  messages clear
  call cavim#config_set({'test_selects': [1, 0], 'test_confirms': [1]})
  CvUpdate errcnt
  return execute('messages')
endfunction

" It never gets ready: nothing is changed.
let s:before = getline(1, '$')
let g:late = 1000000
call TMatch(s:update(), 'CvUpdate: the project is still being indexed; try again in a moment', 'said')
call TEqual(getline(1, '$'), s:before, 'nothing changed')

let g:late = 5
call TMatch(s:update(), 'CvUpdate errcnt: 4 instance(s) updated', 'updated')
call TEqual(g:late, 0, 'it waited')
call TEqual(map(filter(getline(1, '$'), 'v:val =~# "CV stale"'), 'substitute(v:val, "\\s", "", "g")'),
      \ ['/*CVstale:.gone_i(clk_i)*/', '/*CVstale:.alarm_o(alarm[2])*/'], 'stale: a port that no branch has, and one in the branch where it never fits')
call TDone('test_update_indexing')

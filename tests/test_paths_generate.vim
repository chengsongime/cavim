" CvPath, CvWidth and K below generate blocks when the source is all there is
" to go by (the design has an error): the instances slang finds, in a request
" or two per level (Vim froze for half a minute in a library module used
" thousands of times), and never the module around an instance for the instance.
execute 'source' fnameescape(expand('<sfile>:p:h') . '/lib.vim')
set nomore columns=180
let s:dir = TCopyFixture('paths_generate')
execute 'edit' fnameescape(s:dir . '/mid.sv')
call TTrue(TWaitForServer(), 'server ready')
let s:uri = cavim#lsp#buffer_uri()
for s:i in range(300)
  let s:r = cavim#lsp#execute('lazyverilog.instanceIndex', [s:uri, 'LEAF'])
  if s:r.ok && type(s:r.result) == v:t_dict && !get(s:r.result, 'parsing', 0) && !empty(s:r.result.instances) | break | endif
  sleep 50m
endfor
call TTrue(!empty(filter(copy(s:r.result.instances), 'get(v:val, "requires_elaboration", 0)')), 'the index has only the source')

" Count the requests about instances.
let s:hook = tempname()
call mkdir(s:hook . '/autoload/cavim', 'p')
call writefile(['function! cavim#lsp#execute(command, args) abort',
      \ '  if a:command =~# "instanceWidths" | call add(g:asked, a:args) | endif',
      \ '  let l:r = cavim#lsp#rpc("workspace/executeCommand", {"command": a:command, "arguments": a:args})',
      \ '  return has_key(l:r, "error") ? {"ok": 0, "error": l:r.error.message} : {"ok": 1, "result": l:r.result}',
      \ 'endfunction'], s:hook . '/autoload/cavim/lsp.vim')
execute 'source' fnameescape(s:hook . '/autoload/cavim/lsp.vim')

function! s:run(line, word, cmd) abort
  let g:asked = []
  let g:cavim_last_select = []
  call cavim#config_set({'test_selects': [0]})
  unlet! w:cavim_inst_path
  call popup_clear(1)
  messages clear
  call cursor(a:line, 1)
  call search('\<' . a:word . '\>', 'c', a:line)
  execute a:cmd
  return empty(popup_list()) ? '' : join(getbufline(winbufnr(popup_list()[0]), 1, '$'), "\n")
endfunction

call s:run(21, 'q', 'CvPath')
let s:want = []
for s:c in range(4)
  for s:i in range(3)
    call add(s:want, printf('TOP.g_c[%d].g_on.u_mid.g_i[%d].g_wide.u_leaf', s:c, s:i))
  endfor
  for s:i in range(5)
    let s:want += map(['u_deep', 'u_deep2'], 'printf("TOP.g_c[%d].g_on.u_mid.u_stage.g_s[%d].", s:c, s:i) . v:val')
  endfor
endfor
call TEqual(sort(copy(g:cavim_last_select)), sort(s:want), 'CvPath: every instance slang finds')
call TTrue(len(g:asked) <= 3, 'CvPath: a request per level, not per chain: ' . len(g:asked))

let s:p = s:run(4, 'u_leaf', 'CvWidth')
call TEqual(g:cavim_last_select, filter(copy(s:want), 'v:val =~# "u_leaf"'), 'CvWidth: the instances of this statement')
call TMatch(s:p, 'TOP.g_c\[0\].g_on.u_mid.g_i\[0\].g_wide.u_leaf (LEAF)', 'CvWidth: the instance, not its parent')
call TMatch(s:p, 'W: default 1 -> override W \* 2 -> 8', 'CvWidth: its parameter')
let s:p = s:run(4, 'u_leaf', 'normal K')
call TMatch(s:p, 'g_wide.u_leaf (LEAF)', 'K: the same instance')

" An instance that is in the source only: say so.
for [s:line, s:name] in [[6, 'u_thin'], [11, 'u_never']]
  let s:p = s:run(s:line, s:name, 'CvWidth')
  call TEqual([s:p, g:cavim_last_select], ['', []], 'CvWidth on ' . s:name . ': not the module around it')
  call TMatch(execute('messages'), 'no elaborated instance .* in MID', 'CvWidth on ' . s:name . ' says why')
endfor
" The module around the cursor is still the answer where no instance is.
let s:p = s:run(1, 'W', 'CvWidth')
call TMatch(s:p, 'TOP.g_c\[0\].g_on.u_mid (MID)', 'CvWidth in the header of the module')
call TDone('test_paths_generate')

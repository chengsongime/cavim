" Connect with two files that both declare `top`.  The
" server's connectInfo listed the module name twice in one JSON object; Vim's
" decoder refused the whole reply (E938), so :Connect could not start.
execute 'source' fnameescape(expand('<sfile>:p:h') . '/lib.vim')

let s:dir = TCopyFixture('connect_dupmod')
execute 'edit' s:dir . '/variant_a/top.sv'
call TTrue(TWaitForServer(), 'server ready')

" Both variants and the leaf are indexed once the reply lists leaf and top.
function! s:info(lazy) abort
  for l:i in range(100)
    let l:r = cavim#lsp#execute('lazyverilog.connectInfo',
          \ a:lazy ? [cavim#lsp#buffer_uri(), 'lazy'] : [cavim#lsp#buffer_uri()])
    if l:r.ok && type(l:r.result) == v:t_dict && has_key(get(l:r.result, 'modules', {}), 'leaf')
      return l:r
    endif
    sleep 100m
  endfor
  return l:r
endfunction

for s:lazy in [1, 0]
  let s:tag = s:lazy ? 'lazy: ' : 'eager: '
  let s:r = s:info(s:lazy)
  call TTrue(s:r.ok, s:tag . 'connectInfo answered (' . string(get(s:r, 'error', '')) . ')')
  let s:mods = s:r.ok && type(s:r.result) == v:t_dict ? get(s:r.result, 'modules', {}) : {}
  call TTrue(has_key(s:mods, 'top'), s:tag . 'top listed')
  " The asking file's own variant: the nearest declaration wins.
  let s:ports = map(copy(get(get(s:mods, 'top', {}), 'ports', [])), 'v:val.name')
  call TEqual(s:ports, ['i_a', 'o_a'], s:tag . 'top is the asking file''s variant')
endfor

" From the other variant, its own top -- once the server has parsed the
" buffer just opened (until then the request has no asking file to rank by).
execute 'edit' s:dir . '/variant_b/top.sv'
let s:ports = []
for s:i in range(50)
  let s:r = s:info(1)
  let s:mods = s:r.ok && type(s:r.result) == v:t_dict ? get(s:r.result, 'modules', {}) : {}
  let s:ports = map(copy(get(get(s:mods, 'top', {}), 'ports', [])), 'v:val.name')
  if s:ports ==# ['i_b', 'o_b']
    break
  endif
  sleep 100m
endfor
call TEqual(s:ports, ['i_b', 'o_b'], 'from variant_b: its own top')
call TNote('variant_b answered after ' . s:i . ' retries')

" Both variants are loaded now, so their changedtick fingerprint is the same.
let s:uri_b = cavim#lsp#buffer_uri()
let s:uri_a = cavim#lsp#buffer_uri(bufnr(s:dir . '/variant_a/top.sv'))
for s:uri in [s:uri_b, s:uri_a]
  let s:idx = cavim#index#get(s:uri, ['leaf'])
  call TEqual(map(copy(s:idx.instances), 'v:val.file_uri'), [s:uri], 'index uses asking variant')
endfor

call TDone('test_connect_dupmod')

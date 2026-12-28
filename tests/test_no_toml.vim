" A project without lazyverilog.toml is told of, once.
execute 'source' fnameescape(expand('<sfile>:p:h') . '/lib.vim')
set nomore columns=200
let s:dir = TCopyFixture('implicit')
call mkdir(s:dir . '/.git')
call writefile(['ref: refs/heads/main'], s:dir . '/.git/HEAD')
call mkdir(s:dir . '/sim')
call writefile(['../rtl/m_top.sv'], s:dir . '/sim/all.f')
let s:with = TCopyFixture('lint_nowarn')

function! s:said() abort
  return filter(split(execute('messages'), "\n"), 'v:val =~# "no lazyverilog.toml"')
endfunction
" Until the server has a:file, and what then waits for Vim to be idle is done.
" (The client lists the buffer before the server is ready: LspAttached comes later.)
function! s:open(file) abort
  execute 'edit' fnameescape(a:file)
  for l:i in range(300)
    if get(get(g:, 'LspAttachedContext', {}), 'bufnr') == bufnr('%') | break | endif
    sleep 50m
  endfor
  call TTrue(cavim#lsp#is_attached(bufnr('%')), 'attached: ' . fnamemodify(a:file, ':t'))
  let s:idle = 0
  call timer_start(0, {-> extend(s:, {'idle': 1})})
  while !s:idle
    sleep 10m
  endwhile
endfunction

call s:open(s:with . '/m_top.sv')
call TEqual(s:said(), [], 'with one: nothing')
call s:open(s:dir . '/rtl/m_top.sv')
call TEqual(s:said(), ['[Cavim] no lazyverilog.toml: :cvprojectnew writes one; no filelist is read for m_top.sv (found: sim/all.f)'], 'without: told')
call s:open(s:dir . '/ip/m_leaf.sv')
call TEqual(len(s:said()), 1, 'once for the project')
call TDone('test_no_toml')

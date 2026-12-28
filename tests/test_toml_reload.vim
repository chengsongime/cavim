" :CvToml in a project that had no lazyverilog.toml: the server takes the new
" config at once (filelist include dirs, so `DATA_W expands), not after a
" restart.  writefile() fires no BufWritePost, so :CvToml reports it itself.
execute 'source' fnameescape(expand('<sfile>:p:h') . '/lib.vim')
set nomore columns=180
let s:dir = TCopyFixture('widths_include')
" The filelist names its paths through an environment variable, as company
" filelists do (${PROJ}/rtl/...).
let $LV_WIDTHS_ROOT = s:dir
" Not in a repository: :CvToml writes to the current directory.
execute 'cd' fnameescape(s:dir)
call TFalse(filereadable(s:dir . '/lazyverilog.toml'), 'fixture starts without a config')
execute 'edit' fnameescape(s:dir . '/rtl/sys_top.v')
call TTrue(TWaitForServer(), 'server ready')

function! s:din_bits() abort
  let l:w = cavim#width#query(cavim#lsp#buffer_uri(), ['sys_top.u_dp_core'])
  let l:ports = get(get(l:w, 'sys_top.u_dp_core', {}), 'ports', [])
  let l:din = filter(copy(l:ports), 'v:val.name ==# "din"')
  return empty(l:din) ? -1 : l:din[0].bits
endfunction

" Without a config the include directory is unknown: `DATA_W is undefined.
for s:i in range(50)
  if s:din_bits() >= 0 | break | endif
  sleep 100m
endfor
call TEqual(s:din_bits(), 2, 'no config yet: macro width unresolved ([-1:0])')

let g:cavim.test_confirms = [1]
CvToml
call TEqual(g:cavim.test_confirms, [], 'write confirmed')
call TTrue(filereadable(s:dir . '/lazyverilog.toml'), 'config written')
call TEqual(resolve(expand('%:p')), resolve(s:dir) . '/lazyverilog.toml', 'and opened')
execute 'buffer' bufnr(s:dir . '/rtl/sys_top.v')
call TMatch(join(readfile(s:dir . '/lazyverilog.toml'), "\n"), 'vcode = "sim/rtl.f"', 'filelist found')
let s:bits = -1
for s:i in range(100)
  let s:bits = s:din_bits()
  if s:bits == 16 | break | endif
  sleep 100m
endfor
call TEqual(s:bits, 16, 'new config applied without restart: din is [15:0]')
" Its lint rules apply to the open buffer without an edit: the template's
" module naming rule flags sys_top (it used to wait for the first keystroke).
let s:diag = ''
for s:i in range(100)
  let s:diag = cavim#ui#status_diag()
  if s:diag =~# 'W:' | break | endif
  sleep 100m
endfor
call TMatch(s:diag, 'W:\d', 'config lint rules shown without editing')
call TFalse(&modified, 'buffer untouched')
call TDone('test_toml_reload')

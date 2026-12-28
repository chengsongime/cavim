" :CvProjectSwitch where no server runs yet: from lazyverilog.toml, a filelist or
" an empty window (it said "no Cavim LSP client attached" and changed nothing).
execute 'source' fnameescape(expand('<sfile>:p:h') . '/lib.vim')
set nomore columns=200
let s:dir = TCopyFixture('profile')
let s:toml = s:dir . '/lazyverilog.toml'

function! s:run(cmd) abort
  let v:errmsg = ''
  return execute(a:cmd)
endfunction
function! s:ports(want) abort
  for l:i in range(100)
    let l:u = cavim#width#query(cavim#lsp#buffer_uri(), ['chip.u_leaf'])
    let l:got = map(copy(get(get(l:u, 'chip.u_leaf', {}), 'ports', [])), 'v:val.name . ":" . get(v:val, "bits", "?")')
    if l:got == a:want
      break
    endif
    sleep 100m
  endfor
  return l:got
endfunction

execute 'cd' fnameescape(s:dir)
call TEqual(cavim#lsp#has_server(), 0, 'setup: no server')

" ---- an empty window, a filelist, the toml ----
let s:out = s:run('CvProjectSwitch unit')
call TEqual(cavim#profile#selected(s:dir), 'unit', 'empty window: ' . s:out)
call TMatch(s:out, 'CvProjectSwitch: unit; the RTL files opened from now on', 'empty window: said so')
edit sim.f
let s:out = s:run('CvProjectSwitch -')
call TEqual(cavim#profile#selected(s:dir), '', 'filelist: ' . s:out)
call TMatch(s:run('CvProjectSwitch design'), '\[design\] is selected already', 'by its name in the menu')
edit lazyverilog.toml
let g:cavim.test_selects = ['syn']
let s:out = s:run('CvProjectSwitch')
call TEqual(cavim#profile#selected(s:dir), 'syn', 'toml, from the menu: ' . s:out)
call TFalse(s:out =~# 'attached', 'no error: ' . s:out)
call TEqual(cavim#eda#project().filelist, s:dir . '/syn.f', 'the tools use it')
call TMatch(s:run('CvProjectSwitch syn'), 'syn is selected already', 'twice')
call TMatch(s:run('CvProjectSwitch nosuch'), 'no \[profile.nosuch\]', 'an unknown name is an error')
call TEqual(cavim#profile#selected(s:dir), 'syn', 'and changes nothing')

" ---- the report needs the server: it says what to do ----
call TMatch(s:run('CvProject'), 'CvProject: open an RTL file first, that starts the server (it is not running)', ':CvProject')
call TEqual(cavim#lsp#has_server(), 0, 'still no server')

" ---- a selection that cannot be written ----
if system('id -u') + 0 != 0
  call setfperm(s:dir . '/.cache/lazyverilog', 'r-xr-xr-x')
  call TMatch(s:run('CvProjectSwitch -'), 'cannot write .*/.cache/lazyverilog/profile', 'read-only directory')
  call setfperm(s:dir . '/.cache/lazyverilog', 'rwxr-xr-x')
  call TEqual(cavim#profile#selected(s:dir), 'syn', 'read-only directory: unchanged')
endif

" ---- the server that starts then reads the choice ----
execute 'edit' s:dir . '/rtl/chip.sv'
call TTrue(TWaitForServer(), 'server ready')
call TEqual(cavim#lsp#has_server(), 1, 'server runs')
call TEqual(s:ports(['i_data:16', 'i_scan:1', 'o_data:16']), ['i_data:16', 'i_scan:1', 'o_data:16'], 'editor: profile syn')

" ---- and from the toml with the server running, with the comparison ----
edit lazyverilog.toml
let s:out = s:run('CvProjectSwitch -')
call TEqual(cavim#profile#selected(s:dir), '', 'toml with a server: ' . s:out)
call TMatch(join(getbufline(cavim#ui#find_buffer('CavimPreview'), 1, '$'), "\n"), 'filelist: syn.f -> sim.f', 'the difference is shown')
execute 'buffer' bufnr(s:dir . '/rtl/chip.sv')
call TEqual(s:ports(['i_data:8', 'o_data:8']), ['i_data:8', 'o_data:8'], 'editor: [design] again')
call TDone('test_profile_no_server')

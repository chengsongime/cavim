execute 'source' fnameescape(expand('<sfile>:p:h') . '/lib.vim')
set nomore columns=180
let s:dir = TCopyFixture('preprocessor')
execute 'edit' fnameescape(s:dir . '/top.sv')
let s:top = bufnr('%')
let s:uri = cavim#lsp#buffer_uri()
call TTrue(TWaitForServer(), 'ready')

function! s:dim(line) abort
  return !empty(filter(prop_list(a:line, {'bufnr': s:top}), 'v:val.type ==# "CavimInactive" && v:val.length > 0'))
endfunction
function! s:wait(line, want) abort
  for l:i in range(80)
    if s:dim(a:line) == a:want
      return 1
    endif
    sleep 50m
  endfor
  return 0
endfunction
function! s:inspect(ln, word) abort
  call cursor(a:ln, match(getline(a:ln), a:word) + 1)
  let l:id = cavim#preproc#show(0)
  if l:id <= 0
    return 'no popup'
  endif
  let l:t = join(getbufline(winbufnr(l:id), 1, '$'), "\n")
  call popup_close(l:id)
  return l:t
endfunction
call TTrue(s:wait(7, 1), 'automatic inactive text')
call TEqual(map([3,5,7,9,12,14,16], 's:dim(v:val)'), [0,0,1,0,1,1,0], 'nested condition, elsif and else')
call TMatch(s:inspect(7, 'logic'), 'Inactive: `ifndef FROM_LIST', 'nested condition label')
call TMatch(s:inspect(5, 'TWICE'), '`TWICE -> ( ( 3 ) + ( 3 ) )', 'nested function macro expansion')
call TMatch(s:inspect(9, 'BUS'), '`BUS -> 16\nFrom +define+ .*flags.f', 'nested filelist')
call TMatch(s:inspect(16, 'VALUE'), '`VALUE -> 3\nFrom include .*inner.svh:1', 'nested include')
call TMatch(s:inspect(19, 'VALUE'), '`VALUE -> 7\nFrom source .*top.sv:18', 'effective redefinition')
call TMatch(s:inspect(19, 'CFG_WIDTH'), '`CFG_WIDTH -> 12\nFrom lazyverilog.toml', 'same line, TOML macro')
call TMatch(s:inspect(5, 'VALUE'), 'argument of `TWICE.*inner.svh:1', 'argument definition follows include')
call TFalse(&modified, 'painting and inspection read only')
call cursor(9, 13)
CvMacroDef
call TEqual([expand('%:t'), line('.')], ['flags.f', 1], 'jump to nested filelist')
call setline(1, '+define+BUS=24')
write
call TTrue(s:wait(9, 1), 'removing filelist flag changes branch')
call setline(1, '+define+FROM_LIST+BUS=24')
write
call TTrue(s:wait(9, 0), 'filelist save restores active arm')
execute 'buffer' s:top
call TMatch(s:inspect(9, 'BUS'), '`BUS -> 24', 'filelist expansion refreshed')
call cursor(19, 34)
CvMacroDef
call TEqual([expand('%:t'), line('.')], ['lazyverilog.toml', 3], 'jump to TOML')
execute 'buffer' s:top
call cavim#config_set({'inactive_highlight': 0})
call TTrue(s:wait(7, 0), 'highlight off')
let s:old = getline(1, '$')
call cursor(7, 1)
Inst top u_bad
call TEqual(getline(1, '$'), s:old, 'Inst cannot create a skeleton in disabled code')
call TMatch(execute('messages'), 'Inst: inactive branch', 'Inst reports disabled branch')
call TTrue(cavim#preproc#can_insert(9), 'Inst can insert before an active statement')
function! s:edit(line, text) abort
  let l:pos = {'line': a:line-1, 'character': 5}
  return {'range': {'start': l:pos, 'end': l:pos}, 'newText': a:text}
endfunction
let s:header = cavim#lsp#uri_from_fname(s:dir . '/inner.svh')
let s:changes = {s:uri: [s:edit(7, 'BAD')], s:header: [s:edit(1, 'BAD')]}
call TEqual(cavim#lsp#apply_workspace_edit({'changes': s:changes}), -1, 'inactive edit blocked even without dimming')
call TEqual(g:cavim_last_apply.aborted, 'blocked', 'preflight')
call TEqual(getline(1, '$'), s:old, 'no buffer write')
call TEqual(readfile(s:dir . '/inner.svh'), ['`define VALUE 3'], 'no other file changed')
call TEqual(cavim#preproc#blocked(s:uri, [s:edit(9, ' ')]), '', 'active branch allowed')
call cavim#config_set({'inactive_highlight': 1})
call TTrue(s:wait(7, 1), 'highlight on')
execute 'edit' fnameescape(s:dir . '/wiring.sv')
call TTrue(TWaitForServer(), 'wiring server')
sleep 500m
call search('u_on')
CvAutoWire
let s:w = join(getline(1, '$'), "\n")
call TMatch(s:w, 'logic active_wire;', 'AutoWire updates active code')
call TFalse(s:w =~# 'logic disabled_wire;', 'disabled instance skipped')
call TMatch(s:w, '`else\n    source u_off (.y(disabled_wire));\n`endif', 'inactive block unchanged')
execute 'hide buffer' s:top
call cursor(19, 25)
CvMacroDef
call TEqual(line('.'), 18, 'jump to local macro')
call cursor(16, 25)
CvMacroDef
call TEqual([expand('%:t'), line('.')], ['inner.svh', 1], 'jump into nested header')
call setline(1, '`define VALUE 9')
doautocmd TextChanged
sleep 600m
execute 'buffer' s:top
call TMatch(s:inspect(16, 'VALUE'), '`VALUE -> 9', 'unsaved header overlay')
call setline(18, '`define VALUE 42')
doautocmd TextChanged
sleep 400m
call TMatch(s:inspect(19, 'VALUE'), '`VALUE -> 42', 'unsaved source')
execute 'edit' fnameescape(s:dir . '/lazyverilog.toml')
call setline(3, 'define = ["OTHER", "CFG_WIDTH=10"]')
write
call TTrue(s:wait(5, 1), 'TOML save re-evaluates branch')
execute 'buffer' s:top
call TFalse(s:dim(12), 'elsif now active')
call TMatch(s:inspect(19, 'CFG_WIDTH'), '`CFG_WIDTH -> 10', 'updated predefine')
call TDone('test_preprocessor')

" AutoFF under rule 4 ([lint.statement] register_delay): the preview and the
" edit write `<= #DLY` and add `parameter DLY = 0.1;` once.
execute 'source' fnameescape(expand('<sfile>:p:h') . '/lib.vim')

let s:dir = TCopyFixture('autoff_dly')
execute 'edit' s:dir . '/m_dly.sv'
call TTrue(TWaitForServer(), 'server ready')
sleep 400m
let s:uri = cavim#lsp#buffer_uri()
let s:l0 = search('r_count, w_count', 'n') - 1

function! s:count(pat) abort
  return len(filter(getline(1, '$'), 'v:val =~# a:pat'))
endfunction

let s:res = cavim#lsp#execute('lazyverilog.autoffPreview', [s:uri, s:l0])
call TTrue(s:res.ok, 'autoffPreview ok')
call TEqual(get(s:res.result, 'delay', ''), 'DLY', 'server names the delay')
call TEqual(get(s:res.result, 'declaration', ''), 'parameter DLY = 0.1;', 'server offers the declaration')
let s:lines = cavim#codeaction#autoff_preview_lines(s:res.result, 'T')
call TTrue(index(s:lines, '    parameter DLY = 0.1;') >= 0, 'preview shows the declaration')
call TTrue(index(s:lines, "    r_count <= #DLY '0;") >= 0, 'preview shows delayed reset')
call TTrue(index(s:lines, '    r_count <= #DLY w_count;') >= 0, 'preview shows delayed capture')

let g:cavim.test_confirms = [1]
call TEqual(cavim#codeaction#autoff_preview([s:uri, s:l0]), 1, 'apply returns 1')
call TEqual(s:count("^\\s*r_count <= #DLY '0;$"), 1, 'delayed reset inserted')
call TEqual(s:count('^\s*r_count <= #DLY w_count;$'), 1, 'delayed capture inserted')
call TEqual(s:count('^parameter DLY = 0\.1;$'), 1, 'DLY declared once')
call TEqual(search('^parameter DLY', 'n'), search('^// ---', 'n') + 1, 'declaration below the section rule')

" A second register: DLY exists now, so it is not declared again.
call append(search('^logic \[7:0\] r_count', 'n'), 'logic       r_flag, w_flag;')
sleep 600m
let s:l1 = search('r_flag, w_flag', 'n') - 1
let s:res = cavim#lsp#execute('lazyverilog.autoffPreview', [s:uri, s:l1])
call TEqual(get(s:res.result, 'declaration', ''), '', 'no second declaration offered')
let g:cavim.test_confirms = [1]
call TEqual(cavim#codeaction#autoff_preview([s:uri, s:l1]), 1, 'second apply returns 1')
call TEqual(s:count('^parameter DLY = 0\.1;$'), 1, 'still declared once')
call TEqual(s:count('^\s*r_flag <= #DLY w_flag;$'), 1, 'second register delayed')

call TDone('test_autoff_dly')

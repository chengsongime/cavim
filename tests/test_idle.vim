" Pauses while editing, with real keys in a terminal: three bundles crashed at
" the first edit after one (lsp/0011), and no test ever paused.
execute 'source' fnameescape(expand('<sfile>:p:h') . '/lib.vim')
let s:dir = TCopyFixture('lint')
let s:file = s:dir . '/idle.sv'
call writefile(['module idle;', '  logic a;', 'endmodule'], s:file)
let s:out = system('python3 ' . join(map([expand('<sfile>:p:h') . '/idle_edit.py', v:progpath, g:cv_root . '/tests/minimal.vim', s:file, '8'], 'shellescape(v:val)')) . ' 2>&1')
call TEqual(trim(s:out), 'attached 1, edits 8, signal 0', 'Vim survives the pauses')
call TEqual(filter(readfile(s:file), 'v:val =~# "wire w"')[0], 'wire w7;', 'and has every edit')
call TDone('test_idle')

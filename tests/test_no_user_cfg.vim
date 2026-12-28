" A new user has no g:cavim in their vimrc.  Every write path
" (range and whole-file :Format, format on save, workspace edits into a
" background buffer) must work without it and without E121.
execute 'source' fnameescape(expand('<sfile>:p:h') . '/lib.vim')

let s:dir = TCopyFixture('format')
call writefile(readfile(s:dir . '/m_bad.sv'), s:dir . '/other.sv')
call writefile(readfile(s:dir . '/m_bad.sv'), s:dir . '/loaded.sv')

" Start the server with the test config (it names the server binary), then
" drop the variable: from here on the plugin runs as for a user without it.
execute 'edit' s:dir . '/m_bad.sv'
call TTrue(TWaitForServer(), 'server ready')
sleep 300m
let s:bin = fnamemodify(cavim#lsp_path(), ':h')
unlet! g:cavim

" Run a command and return the errors it raised (v:errmsg and exceptions).
function! s:errors(cmd) abort
  let v:errmsg = ''
  try
    silent execute a:cmd
  catch
    return v:exception
  endtry
  return v:errmsg
endfunction

" --- range :Format -------------------------------------------------------------
let s:ff = search('^always_ff', 'n')
call TEqual(s:errors(s:ff . ',' . (s:ff + 8) . 'Format'), '', ':N,MFormat without config: no error')
call TEqual(getline(s:ff), '    always_ff @(posedge clk or negedge rst_n) begin', 'range formatted')

" --- format on save (willSaveWaitUntil, the toml enables it) ----------------------
call setline(line('$'), 'endmodule // saved')
call TEqual(s:errors('write'), '', ':write without config: no error')
call TFalse(&modified, 'buffer written')
call TMatch(join(readfile(s:dir . '/m_bad.sv'), "\n"), "assign o_data = a + bb;",
      \ 'format on save reached the file')

" --- whole-file :Format ------------------------------------------------------------
call TEqual(s:errors('Format'), '', ':Format without config: no error')

" --- workspace edit into a background file (loaded, then not loaded) ---------------
function! s:edit_first_line(fname, text) abort
  return {'changes': {cavim#lsp#uri_from_fname(a:fname): [{'range':
        \ {'start': {'line': 0, 'character': 0}, 'end': {'line': 0, 'character': 0}},
        \ 'newText': a:text . "\n"}]}}
endfunction
" 'directory' names one that is not there, as ~/tmp of the default in a new home.
let &directory = '.,' . s:dir . '/absent'
call bufload(bufadd(s:dir . '/loaded.sv'))
call TEqual(s:errors('call cavim#lsp#apply_workspace_edit(s:edit_first_line("'
      \ . s:dir . '/loaded.sv", "// edited loaded"))'), '', 'edit to a loaded background buffer: no error')
call TEqual(readfile(s:dir . '/loaded.sv')[0], '// edited loaded', 'loaded background buffer written')
call TEqual(s:errors('call cavim#lsp#apply_workspace_edit(s:edit_first_line("'
      \ . s:dir . '/other.sv", "// edited other"))'), '', 'edit to an unloaded file: no error')
call TEqual(readfile(s:dir . '/other.sv')[0], '// edited other', 'unloaded file written')
call TFalse(exists('g:cavim'), 'still no g:cavim after all write paths')

" --- a Vim that never had the variable: startup and :Format -------------------------
let s:out = tempname()
call writefile(readfile(s:dir . '/m_bad.sv'), s:dir . '/fresh.sv')
call system(printf('cd %s && PATH=%s:$PATH CV_NO_USER_CFG=1 %s -Nu %s -i NONE -es -c %s -c %s </dev/null',
      \ shellescape(s:dir), shellescape(s:bin), shellescape(v:progpath),
      \ shellescape(g:cv_root . '/tests/minimal.vim'),
      \ shellescape('source ' . g:cv_root . '/tests/lib.vim'),
      \ shellescape('let v:errmsg = "" | edit fresh.sv | let g:r = [TWaitForServer()] | sleep 300m'
      \   . ' | silent! Format | call writefile(g:r + [exists("g:cavim"), v:errmsg, getline(1)], "' . s:out . '") | qa!')))
let s:r = filereadable(s:out) ? readfile(s:out) : ['no output']
call TEqual(get(s:r, 0, ''), '1', 'fresh Vim: server found on PATH and ready')
call TEqual(get(s:r, 1, ''), '0', 'fresh Vim: g:cavim never defined')
call TEqual(get(s:r, 2, ''), '', 'fresh Vim: no error from startup or :Format')
call TEqual(get(s:r, 3, ''), 'module m_bad(', 'fresh Vim: :Format applied')

call TDone('test_no_user_cfg')

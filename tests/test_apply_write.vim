" Workspace edits that reach files other than the current buffer: preflight
" checks (read-only, changed on disk, the user's unsaved changes), writing with
" :write (no W11, file format kept) and per-file failure reports.
execute 'source' fnameescape(expand('<sfile>:p:h') . '/lib.vim')

let s:dir = TCopyFixture('format')
let s:src = readfile(s:dir . '/m_bad.sv')

" A fresh copy of the fixture module under a new name.
function! s:file(name) abort
  let l:f = s:dir . '/' . a:name
  call writefile(s:src, l:f)
  return l:f
endfunction

" WorkspaceEdit inserting a:text as line 1 of each file.
function! s:edit(files, text) abort
  let l:changes = {}
  for l:f in a:files
    let l:changes[cavim#lsp#uri_from_fname(l:f)] = [{'range':
          \ {'start': {'line': 0, 'character': 0}, 'end': {'line': 0, 'character': 0}},
          \ 'newText': a:text . "\n"}]
  endfor
  return {'changes': l:changes}
endfunction

" Files Vim finds changed on disk behind its back (what raises W11).
let g:changed_shell = []
autocmd FileChangedShell * call add(g:changed_shell, fnamemodify(expand('<afile>'), ':t'))
      \ | let v:fcs_choice = ''
function! s:w11(bnr) abort
  let g:changed_shell = []
  execute 'checktime' a:bnr
  return g:changed_shell
endfunction

call writefile(['module cur;', 'endmodule'], s:dir . '/cur.sv')
execute 'edit' s:dir . '/cur.sv'
let s:cur = bufnr('%')
" (An edit that no server can check is asked about: test_edit_unchecked.)
call TTrue(TWaitForServer(), 'server ready')

" ---- not loaded file, CRLF line ends: written through a buffer ---------------
let s:dos = s:file('dos.sv')
call writefile(map(copy(s:src), 'v:val . "\r"'), s:dos)
call TEqual(cavim#lsp#apply_workspace_edit(s:edit([s:dos], '// a')), 1, 'unloaded: one file touched')
call TEqual(g:cavim_last_apply.saved, [s:dos], 'unloaded: reported as saved')
call TEqual(readfile(s:dos, 'b')[0:1], ["// a\r", s:src[0] . "\r"], 'unloaded: written, CRLF kept')
call TEqual(s:w11(bufnr(s:dos)), [], 'unloaded: no W11 afterwards')
call TFalse(getbufvar(bufnr(s:dos), '&modified'), 'unloaded: buffer not left modified')
call TEqual(bufnr('%'), s:cur, 'current buffer unchanged')

" ---- loaded in the background, unmodified ------------------------------------
let s:bg = s:file('bg.sv')
call bufload(bufadd(s:bg))
call TEqual(cavim#lsp#apply_workspace_edit(s:edit([s:bg], '// b')), 1, 'background: applied')
call TEqual(readfile(s:bg)[0], '// b', 'background: written')
call TEqual(s:w11(bufnr(s:bg)), [], 'background: no W11')

" ---- current buffer has unsaved changes, 'nohidden': writing others still works -
set nohidden
call setline(1, 'module cur; // typing')
let s:other = s:file('other.sv')
call TEqual(cavim#lsp#apply_workspace_edit(s:edit([s:other], '// c')), 1, 'nohidden + modified current: applied')
call TEqual(readfile(s:other)[0], '// c', 'nohidden + modified current: other file written')
call TTrue(&modified && getline(1) ==# 'module cur; // typing', 'current buffer keeps the user''s change unsaved')
call TFalse(&hidden, '''hidden'' restored')
set hidden

" ---- the user's unsaved changes in a background buffer: ask first --------------
let s:dirty = s:file('dirty.sv')
let s:dbn = bufadd(s:dirty)
call bufload(s:dbn)
call setbufline(s:dbn, 2, '// user change')
let s:ok = s:file('ok.sv')
call cavim#config_set({'test_confirms': [0]})
call TEqual(cavim#lsp#apply_workspace_edit(s:edit([s:ok, s:dirty], '// d')), -1, 'unsaved + Cancel: -1')
call TMatch(get(g:, 'cavim_last_confirm', ''), 'unsaved changes:\n  .*dirty\.sv', 'confirm names the file')
call TEqual(g:cavim_last_apply.aborted, 'cancelled', 'unsaved + Cancel: reported')
call TEqual(readfile(s:ok)[0], s:src[0], 'unsaved + Cancel: other files untouched')
call TEqual(getbufline(s:dbn, 1, 2), [s:src[0], '// user change'], 'unsaved + Cancel: buffer untouched')
call TEqual(readfile(s:dirty), s:src, 'unsaved + Cancel: disk untouched')
call cavim#config_set({'test_confirms': [1]})
call TEqual(cavim#lsp#apply_workspace_edit(s:edit([s:ok, s:dirty], '// d')), 2, 'unsaved + Apply: both applied')
call TEqual(readfile(s:dirty)[0:2], ['// d', s:src[0], '// user change'], 'unsaved + Apply: saved with the user''s change')
call TEqual(readfile(s:ok)[0], '// d', 'unsaved + Apply: other file saved')

" ---- read-only file: nothing is applied anywhere ------------------------------
let s:ro = s:file('ro.sv')
call setfperm(s:ro, 'r--r--r--')
let s:ok2 = s:file('ok2.sv')
let v:errmsg = ''
call TEqual(cavim#lsp#apply_workspace_edit(s:edit([s:ok2, s:ro], '// e')), -1, 'read-only: -1')
call TEqual(g:cavim_last_apply.aborted, 'blocked', 'read-only: reported as blocked')
call TMatch(execute('messages'), 'no file was changed:\n  .*ro\.sv: read-only', 'read-only: message names file and reason')
call TEqual(readfile(s:ok2)[0], s:src[0], 'read-only: other file untouched')
call TTrue(bufnr(s:ok2) < 0 || !getbufvar(bufnr(s:ok2), '&modified'), 'read-only: no buffer modified')

" ---- loaded, unmodified, but changed on disk since ----------------------------
let s:ext = s:file('ext.sv')
call bufload(bufadd(s:ext))
call writefile(['// written by another tool'] + s:src, s:ext)
call TEqual(cavim#lsp#apply_workspace_edit(s:edit([s:ext], '// f')), -1, 'changed on disk: -1')
call TMatch(execute('messages'), 'ext\.sv: changed on disk', 'changed on disk: reported')
call TEqual(readfile(s:ext)[0], '// written by another tool', 'changed on disk: disk content kept')

" ---- write fails for one file: reported per file, others saved ------------------
let s:bad = s:file('bad.sv')
let s:good = s:file('good.sv')
autocmd BufWritePre bad.sv throw 'disk quota exceeded'
call TEqual(cavim#lsp#apply_workspace_edit(s:edit([s:good, s:bad], '// g')), 2, 'write failure: both applied')
call TEqual(g:cavim_last_apply.saved, [s:good], 'write failure: good file saved')
call TEqual(map(copy(g:cavim_last_apply.failed), 'v:val[0]'), [s:bad], 'write failure: bad file listed')
call TMatch(get(get(g:cavim_last_apply.failed, 0, []), 1, ''), 'disk quota exceeded', 'write failure: reason kept')
call TMatch(execute('messages'), 'could not be saved:\n  .*bad\.sv: .*disk quota exceeded', 'write failure: message names file and reason')
call TTrue(getbufvar(bufnr(s:bad), '&modified'), 'write failure: change kept in the buffer')
autocmd! BufWritePre bad.sv

" ---- open in another window: changed, not saved, reported ----------------------
let s:vis = s:file('vis.sv')
execute 'split' s:vis
wincmd p
call TEqual(cavim#lsp#apply_workspace_edit(s:edit([s:vis], '// h')), 1, 'visible: applied')
call TEqual(g:cavim_last_apply.unsaved, [s:vis], 'visible: reported as unsaved')
call TEqual(readfile(s:vis)[0], s:src[0], 'visible: not written')

" ---- saved whole or not at all -------------------------------------------------
" One file of the edit is shown in a window: every file keeps its change in
" its buffer, so quitting without saving leaves no half of the edit on disk.
let s:h1 = s:file('h1.sv')
let s:h2 = s:file('h2.sv')
call TEqual(cavim#lsp#edit_stays_unsaved([s:h1, s:h2]), 0, 'hidden files only: saved')
call TEqual(cavim#lsp#edit_stays_unsaved([s:h1, s:vis]), 1, 'with a shown file: stays unsaved')
call TEqual(cavim#connect#file_state(s:h1), 'saved, will be saved', 'state alone: will be saved')
call TEqual(cavim#connect#file_state(s:h1, [s:h1, s:vis]), 'saved, change stays unsaved in its buffer',
      \ 'state with a shown file in the edit: stays unsaved')
let g:cavim_last_notify = ''
call TEqual(cavim#lsp#apply_workspace_edit(s:edit([s:h1, s:vis, s:h2], '// i')), 3, 'shown + hidden: applied')
call TEqual(g:cavim_last_apply.saved, [], 'shown + hidden: nothing saved')
call TEqual(sort(copy(g:cavim_last_apply.unsaved)), sort([s:h1, s:h2, s:vis]), 'shown + hidden: all reported unsaved')
call TEqual([readfile(s:h1), readfile(s:h2)], [s:src, s:src], 'shown + hidden: disk untouched')
call TTrue(getbufvar(bufnr(s:h1), '&modified') && getbufvar(bufnr(s:h2), '&modified'), 'hidden buffers hold the change')
call TMatch(get(g:, 'cavim_last_notify', ''), '^Changed, not saved (.*:wall saves them together): ', 'message says how to save')
silent wall
call TEqual([readfile(s:h1)[0], readfile(s:h2)[0], readfile(s:vis)[0]], ['// i', '// i', '// i'], ':wall saves every file')

" The current buffer in the edit: the same.
let s:h3 = s:file('h3.sv')
call TEqual(cavim#lsp#apply_workspace_edit(s:edit([s:h3, s:dir . '/cur.sv'], '// j')), 2, 'current + hidden: applied')
call TEqual(g:cavim_last_apply.saved, [], 'current + hidden: nothing saved')
call TEqual(readfile(s:h3), s:src, 'current + hidden: hidden file not written')
call TEqual(getline(1), '// j', 'current buffer changed')

" autowrite off: nothing is saved either.
call cavim#config_set({'autowrite_workspace_edits': 0})
call TEqual(cavim#lsp#edit_stays_unsaved([s:h1]), 1, 'autowrite off: stays unsaved')
call cavim#config_set({'autowrite_workspace_edits': 1})

call TDone('test_apply_write')

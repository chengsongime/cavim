" A file of a multi-file edit that another running Vim has open: that Vim's
" unsaved text would be lost, so the file is named before anything is changed.
" (tests/minimal.vim sets 'noswapfile'; users have swap files.)
execute 'source' fnameescape(expand('<sfile>:p:h') . '/lib.vim')
set nomore hidden swapfile directory=.,~/tmp,/var/tmp,/tmp

let s:dir = resolve(TCopyFixture('format'))
let s:src = readfile(s:dir . '/m_bad.sv')
execute 'edit' fnameescape(s:dir . '/m_bad.sv')
call TTrue(TWaitForServer(), 'server ready')

function! s:file(name) abort
  call writefile(s:src, s:dir . '/' . a:name)
  return s:dir . '/' . a:name
endfunction
function! s:apply(files, text, answers) abort
  let l:changes = {}
  for l:f in a:files
    let l:changes[cavim#lsp#uri_from_fname(l:f)] = [{'range':
          \ {'start': {'line': 0, 'character': 0}, 'end': {'line': 0, 'character': 0}},
          \ 'newText': a:text . "\n"}]
  endfor
  let g:cavim_last_confirm = ''
  call cavim#config_set({'test_confirms': a:answers})
  return cavim#lsp#apply_workspace_edit({'changes': l:changes})
endfunction

" Another Vim with file open that stays until it is told to end: with unsaved text,
" or with a:1 = [command before it is opened, command after].
function! s:other_vim(file, ...) abort
  let l:flag = a:file . '.up'
  let l:script = a:file . '.vim'
  call writefile(['set nocompatible swapfile nomore directory=.'] + (a:0 ? a:1[:0] : []) + ['edit ' . fnameescape(a:file)]
        \ + (a:0 ? a:1[1:] : ['call setline(1, "// not saved yet")', 'preserve'])
        \ + ['call writefile([], ' . string(l:flag) . ')', 'sleep 100'], l:script)
  let l:job = job_start([v:progpath, '-Nu', 'NONE', '-i', 'NONE', '-es', '-S', l:script], {'in_io': 'null', 'out_io': 'null', 'err_io': 'null'})
  for l:i in range(500)
    if filereadable(l:flag) | break | endif
    sleep 20m
  endfor
  call TTrue(filereadable(l:flag), 'the other Vim has ' . fnamemodify(a:file, ':t'))
  return l:job
endfunction

function! s:heads() abort
  return map([s:a, s:b, s:c], 'readfile(v:val)[0]')
endfunction

let s:a = s:file('a.sv')
let s:b = s:file('b.sv')
let s:c = s:file('c.sv')
let s:job = s:other_vim(s:b)
call TEqual(len(glob(s:dir . '/.b.sv.s*', 1, 1)), 1, 'with its swap file')

" 1. Named, and with Cancel nothing is changed.
call TEqual(s:apply([s:a, s:b, s:c], '// 1', [0]), -1, 'cancelled')
call TMatch(g:cavim_last_confirm, 'Another running Vim has these files open.*\n  [^\n]*b\.sv: unsaved changes, process ' . job_info(s:job).process,
      \ 'names the file and that Vim')
call TFalse(g:cavim_last_confirm =~# '[ac]\.sv:', 'and no other file')
call TEqual(g:cavim_last_apply.aborted, 'cancelled', 'reported')
call TEqual(s:heads(), repeat([s:src[0]], 3), 'no file is changed')
call TEqual(filter([s:a, s:b, s:c], 'bufloaded(v:val)'), [], 'nor loaded')

" 2. The user may want it all the same: then every file is written, not only
" those before the one with the swap file (error E325 ended the edit there).
call TEqual(s:apply([s:a, s:b, s:c], '// 2', [1]), 3, 'applied when the user says so')
call TEqual(s:heads(), repeat(['// 2'], 3), 'every file is written')
call TEqual(sort(copy(g:cavim_last_apply.saved)), [s:a, s:b, s:c], 'and reported')

" 3. That Vim crashed: its swap file is no reason to ask, and does not end the edit.
%bwipeout!
execute 'edit' fnameescape(s:dir . '/m_bad.sv')
call TSignal('KILL', job_info(s:job).process)
for s:i in range(250)
  if job_status(s:job) !=# 'run' | break | endif
  sleep 20m
endfor
call TTrue(!empty(glob(s:dir . '/.b.sv.swp', 1)), 'the swap file is still there')
call TEqual(s:apply([s:a, s:b, s:c], '// 3', []), 3, 'applied')
call TEqual(g:cavim_last_confirm, '', 'no question')
call TEqual(s:heads(), repeat(['// 3'], 3), 'every file is written')

" 4. Swap files in one directory for all, named after the whole path; and one
" there of a file with the same name elsewhere.
%bwipeout!
execute 'edit' fnameescape(s:dir . '/m_bad.sv')
call mkdir(s:dir . '/swap')
call mkdir(s:dir . '/sub')
let s:d = s:file('d.sv')
let s:job = s:other_vim(s:d, ['set directory=' . fnameescape(s:dir . '/swap//'), 'preserve'])
let &directory = s:dir . '/swap//'
call TEqual(s:apply([s:a, s:d], '// 4', [0]), -1, 'whole path: asked')
call TMatch(g:cavim_last_confirm, '\n  [^\n]*d\.sv: process \d', 'without unsaved changes')
call job_stop(s:job)
let s:job = s:other_vim(s:file('sub/a.sv'), ['set directory=' . fnameescape(s:dir . '/swap'), 'preserve'])
let &directory = s:dir . '/swap'
call TEqual(s:apply([s:a, s:c], '// 5', []), 2, 'the a.sv of another directory: applied')
call TEqual(g:cavim_last_confirm, '', 'no question')
call TEqual(s:apply([s:dir . '/sub/a.sv', s:c], '// 6', [0]), -1, 'that one: asked')
call job_stop(s:job)

" 5. :CvConnect and :cvupdate load the files of the route first, for the server.
" That must not end them (error E325), nor count as opened by the user: the edit
" that comes then would overwrite the other Vim's text without a question.
set directory=.
let s:e = s:file('e.sv')
let s:job = s:other_vim(s:e)
call TEqual(cavim#connect#open_route_files([cavim#lsp#uri_from_fname(s:e)]), 1, 'route files opened')
call TTrue(bufloaded(s:e), 'loaded here')
call TEqual(getbufline(bufnr(s:e), 1, '$'), s:src, 'with the text on disk')
call TEqual(s:apply([s:c, s:e], '// 7', [0]), -1, 'asked all the same')
call TMatch(g:cavim_last_confirm, '\n  [^\n]*e\.sv: unsaved changes, process ' . job_info(s:job).process, 'named')
call TEqual(readfile(s:e), s:src, 'not changed')
call job_stop(s:job)

" 6. :CvUndo loads a file closed since: a swap file does not end it half way.
%bwipeout!
execute 'edit' fnameescape(s:dir . '/m_bad.sv')
let s:f = s:file('f.sv')
let s:h = s:file('h.sv')
let s:old = {(s:f): {'before': s:src}, (s:h): {'before': s:src}}
let s:edit = {}
for s:name in [s:f, s:h]
  let s:edit[cavim#lsp#uri_from_fname(s:name)] = [{'range': {'start': {'line': 0, 'character': 0},
        \ 'end': {'line': 0, 'character': 0}}, 'newText': "// 8\n"}]
endfor
call TEqual(cavim#connect#apply_plan('f -> h', s:old, {'changes': s:edit}), 1, 'applied')
execute 'bwipeout' bufnr(s:f)
let s:job = s:other_vim(s:f, ['', 'preserve'])
call TSignal('KILL', job_info(s:job).process)
call cavim#config_set({'test_confirms': [1]})
CvUndo
call TEqual([readfile(s:f), readfile(s:h)], [s:src, s:src], 'both files are as before')
call TDone('test_edit_swap')

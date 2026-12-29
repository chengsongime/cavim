" The Vim of the offline bundle has not all languages (scripts/el7/vim-languages.txt):
" each one that it has loads without an error, so nothing it needs was left out, and
" those of a chip project are there.
execute 'source' fnameescape(expand('<sfile>:p:h') . '/lib.vim')
filetype plugin indent on
syntax on
let s:bad = []
let s:seen = 0
function! s:try(name) abort
  let v:errmsg = ''
  enew!
  try
    execute 'setlocal filetype=' . a:name
  catch
    let v:errmsg = v:exception . ' ' . v:throwpoint
  endtry
  let s:seen += 1
  " (Some files of Vim try things with :silent!; a file or function that is not there counts.)
  if v:errmsg =~# '^Vim\|E484\|E117\|E121'
    call add(s:bad, a:name . ': ' . v:errmsg)
  endif
  return get(b:, 'current_syntax', '')
endfunction
for s:name in ['systemverilog', 'verilog', 'vhdl', 'tcl', 'sdc', 'spice', 'python', 'perl', 'sh', 'csh', 'tcsh', 'make', 'cmake', 'c', 'cpp',
      \ 'awk', 'sed', 'ruby', 'lua', 'java', 'json', 'yaml', 'toml', 'xml', 'html', 'markdown', 'rst', 'tex', 'dosini', 'conf', 'csv', 'diff',
      \ 'gitcommit', 'man', 'log', 'vim', 'help', 'qf']
  call TTrue(s:try(s:name) !=# '', s:name . ' has highlighting')
endfor
let s:kinds = {}
for s:file in globpath($VIMRUNTIME, 'syntax/*.vim', 0, 1) + globpath($VIMRUNTIME, 'ftplugin/*.vim', 0, 1) + globpath($VIMRUNTIME, 'indent/*.vim', 0, 1)
  let s:kinds[fnamemodify(s:file, ':t:r')] = 1
endfor
" (These are no languages, or start something.)
for s:name in ['syntax', 'synload', 'syncolor', 'nosyntax', 'manual', 'whitespace', '2html', 'colortest', 'hitest']
  silent! call remove(s:kinds, s:name)
endfor
call TTrue(len(s:kinds) > 150, 'languages: ' . len(s:kinds))
" (With a whole Vim those that the bundle has.)
let s:list = g:cv_root . '/scripts/el7/vim-languages.txt'
if filereadable(s:list)
  let s:keep = split(join(filter(readfile(s:list), 'v:val !~# "^#"')))
  call filter(s:kinds, 'index(s:keep, v:key) >= 0')
endif
for s:name in sort(keys(s:kinds))
  call s:try(s:name)
endfor
call TEqual(s:bad, [], 'each language loads')
if g:cv_root =~# '/pack/cavim/start/cavim$'
  call TTrue(!filereadable($VIMRUNTIME . '/syntax/cobol.vim'), 'the bundle: one that nobody needs is not there')
endif
let s:doc = {}
for s:line in readfile($VIMRUNTIME . '/doc/tags')
  let s:doc[get(split(s:line, "\t"), 1, '')] = 1
endfor
call TEqual(filter(sort(keys(s:doc)), '!filereadable($VIMRUNTIME . "/doc/" . v:val)'), [], 'no help tag of a file that is not there')
call TDone('test_languages')

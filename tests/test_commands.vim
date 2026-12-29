" The list of commands (autoload/cavim/commands.vim), their earlier names, :cv.
execute 'source' fnameescape(expand('<sfile>:p:h') . '/lib.vim')
scriptencoding utf-8

" [attributes, definition] of a user command, as :command shows them.
function! s:definition(name) abort
  for l:line in split(execute('verbose command ' . a:name), "\n")
    let l:m = matchlist(l:line, '^\(.\{4}\)' . a:name . '\s\+\(.*\)$')
    if !empty(l:m)
      return l:m[1:2]
    endif
  endfor
  return []
endfunction

let s:names = cavim#commands#names()
let s:old = cavim#commands#old()

" --- the list and the plugin agree ---------------------------------------------------
call TEqual(filter(copy(s:names), 'exists(":" . v:val) != 2'), [], 'every listed command is defined')
call TEqual(len(uniq(sort(copy(s:names)))), len(s:names), 'and listed once')
let s:defined = []
for s:line in readfile(expand('<sfile>:p:h:h') . '/plugin/cavim.vim')
  call add(s:defined, matchstr(s:line, '^command!\%( -\S\+\)* \zs\u\w*'))
  call add(s:defined, matchstr(s:line, '^call s:renamed(''\w\+'', ''\zs\w\+'))
endfor
call filter(s:defined, 'v:val !=# "" && v:val !=# "Cv"')
call TEqual(sort(copy(s:defined)), sort(copy(s:names)), 'every command of the plugin is listed')
call TEqual(filter(copy(s:names), 'v:val !~# "^\\(Cv\\|Vcs\\|SpyGlass\\|Verdi\\)"'), [], 'Cv..., or the name of the tool')

" --- the earlier names do the same ----------------------------------------------------
call TEqual(len(s:old), 23, 'earlier names')
for [s:from, s:to] in items(s:old)
  call TTrue(index(s:names, s:to) >= 0 && index(s:names, s:from) < 0, s:from . ': only ' . s:to . ' is listed')
  let s:def = s:definition(s:to)
  call TTrue(!empty(s:def), s:to . ' has a definition')
  call TEqual(s:definition(s:from), s:def, s:from . ' is ' . s:to)
endfor

" A plugin of the user with a command of that name (:RtlTree of automatic-verilog):
" theirs works, without an error, whether it loads before or after this one.
let s:own = tempname()
call mkdir(s:own . '/plugin', 'p')
call writefile(['command -nargs=? RtlTree let g:mine = "own"'], s:own . '/plugin/rtl.vim')
function! s:beside(cmd, use) abort
  let l:out = tempname()
  call writefile(['function! Report(...) abort',
        \ '  call writefile([string([get(g:, "mine", ""), exists(":CvTree"), exists(":LintAll"), filter(split(execute("messages"), "\n"), {_, v -> v =~# "^E\\d\\|^Error"})])], ' . string(l:out) . ')',
        \ '  qall!', 'endfunction', a:use, 'autocmd VimEnter * call Report()'], l:out . '.vim')
  call system(printf('timeout 60 %s -Nu %s -i NONE --cmd %s -S %s </dev/null >/dev/null 2>&1', shellescape(v:progpath),
        \ shellescape(g:cv_root . '/tests/minimal.vim'), shellescape(a:cmd), shellescape(l:out . '.vim')))
  return filereadable(l:out) ? eval(readfile(l:out)[0]) : ['no output']
endfunction
call TEqual(s:beside('set rtp+=' . s:own, 'RtlTree'), ['own', 2, 2, []], 'a plugin that loads later')
call TEqual(s:beside('source ' . s:own . '/plugin/rtl.vim', 'RtlTree'), ['own', 2, 2, []], 'a plugin that loads first')
call TEqual(s:beside('let g:mine = "none"', 'let g:mine = exists(":Connect") . exists(":ConnectGroup") | CvFavs | let g:mine .= exists(":Connect") . exists(":ConnectGroup")'),
      \ ['0022', 2, 2, []], 'and then all of them')
call TEqual(s:beside('let g:mine = "none"', 'let g:mine = exists(":CvFavs") | CvFavs | let g:mine .= exists(":CvFavs")'),
      \ ['02', 2, 2, []], 'an earlier name used before Vim has started')

" --- :cv ------------------------------------------------------------------------------
let g:calls = []
runtime autoload/cavim/tree.vim autoload/cavim.vim
function! cavim#tree#command(rev, args) abort
  call add(g:calls, ['tree', a:rev, a:args])
endfunction
function! cavim#cmd_format(range, line1, line2) abort
  call add(g:calls, ['format', a:range, a:line1, a:line2])
endfunction
" Pick a command in the menu, by typing.
function! s:pick(keys) abort
  let g:calls = []
  call feedkeys(a:keys, 'xt')
  return g:calls
endfunction
call setline(1, ['a', 'b', 'c', 'd'])

let g:cavim = {'test_selects': [-1]}
Cv
let s:labels = copy(g:cavim_last_select)
call TEqual(len(s:labels), len(s:names), 'the menu has every command')
call TMatch(s:labels[index(s:names, 'CvConnectGroup')], '^连线 \+cvconnectgroup A\.out B\.in \[NAME\] \+按前缀', 'group, name, arguments, description')
let s:at = map(copy(s:labels), {i, v -> strdisplaywidth(matchstr(v, '^.\{-}\ze' . tolower(s:names[i]) . '\>'))})
call TEqual(uniq(sort(s:at)), [8], 'the names are in one column')
call TMatch(s:labels[0], '^工程 \+cvprojectnew ', 'a new project starts with the first one')
call TMatch(g:cavim_last_select_prompt, '^Cavim .*Ctrl-Space', 'the key for the completion menu')
unlet g:cavim.test_selects

call TEqual(s:pick(":cv\<CR>cvtreee\<CR>"), [['tree', 2, '']], ':cv, a name typed, <CR>: it runs')
call TEqual(s:pick(":cv\<CR>展开后\<CR>"), [['tree', 2, '']], 'found by its description')
call TEqual(s:pick(":cv\<CR>cvtree\<Esc>"), [], '<Esc>: nothing runs')
call TEqual(s:pick(":cv\<CR>cvformat\<CR>"), [['format', 0, 1, 1]], 'without a selection')
call TEqual(s:pick("ggVj:cv\<CR>cvformat\<CR>"), [['format', 2, 1, 2]], 'the selected lines go to the command')
call TEqual(s:pick("ggVj:cv\<CR>cvtreee\<CR>"), [['tree', 2, '']], 'and not to one that takes none')

" needed arguments: the command waits on the command line
let g:line = ''
cnoremap <expr> <F12> execute('let g:line = getcmdline()')
call feedkeys(":cv\<CR>cvinst\<CR>\<F12>\<C-U>\<C-C>", 'xt')
call TEqual(g:line, 'cvinst ', 'arguments needed: typed for the user')
call feedkeys("ggVj:cv\<CR>cvseq\<CR>\<F12>\<C-U>\<C-C>", 'xt')
call TEqual(g:line, '1,2cvseq ', 'with the selected lines')

" --- a Vim that cannot show Chinese -----------------------------------------------------
let s:out = tempname()
let s:lines = ['set encoding=latin1', 'let g:cavim = {"test_selects": [-1]}',
      \ 'execute "set rtp^=" . ' . string(fnameescape(expand('<sfile>:p:h:h'))),
      \ 'call cavim#commands#menu(0, 1, 1)',
      \ 'call writefile(g:cavim_last_select, ' . string(s:out) . ')', 'qa!']
call writefile(s:lines, s:out . '.vim')
call system(shellescape(v:progpath) . ' -es -u NONE -i NONE -N -S ' . shellescape(s:out . '.vim') . ' < /dev/null')
let s:plain = filereadable(s:out) ? readfile(s:out) : []
call TEqual(len(s:plain), len(s:names), 'latin1: the menu is there')
call TEqual(filter(copy(s:plain), 'v:val !~# "^[a-z][ -~]*$"'), [], 'latin1: names and arguments only')

" --- a GBK Vim ------------------------------------------------------------------------
let s:lines[0] = 'set encoding=cp936'
call writefile(s:lines, s:out . '.vim')
call system(shellescape(v:progpath) . ' -es -u NONE -i NONE -N -S ' . shellescape(s:out . '.vim') . ' < /dev/null')
call TEqual(map(readfile(s:out), 'iconv(v:val, "cp936", "utf-8")'), s:labels, 'cp936: the same menu')

call TDone('test_commands')

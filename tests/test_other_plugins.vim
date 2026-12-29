" Plugins in ~/.vim that want the same as Cavim: the filetype of the RTL files, the
" LSP client, the completion menu, <CR> and <Tab>, checks, pairs, signs.  Small
" stand-ins with the switches and mappings the real ones document, in a home of
" their own, started as the bundle starts ($VIM/vimrc, then ~/.vimrc, then plugins).
execute 'source' fnameescape(expand('<sfile>:p:h') . '/lib.vim')

let s:bundle = g:cv_root . '/scripts/el7/bundle'
let s:vimrc = filereadable(s:bundle . '/system-vimrc') ? s:bundle . '/system-vimrc' : $VIM . '/vimrc'
let s:pack = filter(split(&packpath, ','), {_, d -> filereadable(d . '/pack/cavim/opt/lsp/plugin/lsp.vim')})
call TTrue(filereadable(s:vimrc) && !empty(s:pack), 'the vimrc of the bundle and the LSP client')
let s:tmp = tempname()
call mkdir(s:tmp . '/vim/vimfiles/pack/cavim/start', 'p')
call system('ln -s ' . shellescape(s:pack[0] . '/pack/cavim/opt') . ' ' . shellescape(s:tmp . '/vim/vimfiles/pack/cavim/opt')
      \ . ' && mkdir ' . shellescape(s:tmp . '/vim/vimfiles/pack/cavim/start/cavim')
      \ . ' && cd ' . shellescape(g:cv_root) . ' && cp -r $(ls -d plugin autoload ftdetect ftplugin indent syntax after snippets templates 2>/dev/null) '
      \ . shellescape(s:tmp . '/vim/vimfiles/pack/cavim/start/cavim')
      \ . ' && cp ' . shellescape(s:vimrc) . ' ' . shellescape(s:tmp . '/vim/vimrc'))
let s:rtl = TCopyFixture('inst')

" Start with these files in the home ({name: lines}), open file, run the commands
" and return the values of the expressions; the messages of the start come last.
let s:n = 0
" (said: what Cavim has to say at the start, nothing by default; the empty lines
" are for "Press ENTER" behind it.)
function! s:start(files, file, commands, exprs, said = []) abort
  let s:n += 1
  let l:home = s:tmp . '/home' . s:n
  call mkdir(l:home, 'p')
  for [l:name, l:lines] in items(a:files)
    call mkdir(fnamemodify(l:home . '/' . l:name, ':h'), 'p')
    call writefile(l:lines, l:home . '/' . l:name)
  endfor
  let l:out = l:home . '/out'
  " (-u: a Vim of the system reads another file than $VIM/vimrc.)
  call writefile(['source $VIM/vimrc', 'if filereadable(expand("~/.vimrc"))', '  source ~/.vimrc', 'endif',
        \ 'let g:cavim = extend({"lsp_path": ' . string(cavim#lsp_path()) . ', "auto_confirm": 1}, get(g:, "cavim", {}))'], l:home . '/rc')
  call writefile(['let g:start = split(execute("messages"), "\n")'] + a:commands
        \ + ['call writefile([json_encode([' . join(a:exprs + ['g:start'], ', ') . '])], ' . string(l:out) . ')', 'qall!'], l:home . '/run.vim')
  call system((empty(a:said) ? '' : 'yes "" | head -500 | ') . printf('(cd %s && HOME=%s VIM=%s VIMRUNTIME=%s timeout 60 %s -N -u %s -i NONE -X --not-a-term %s -S %s ' . (empty(a:said) ? '</dev/null' : '') . ') >' . shellescape(l:home . '/log') . ' 2>&1',
        \ shellescape(s:rtl), shellescape(l:home), shellescape(s:tmp . '/vim'), shellescape($VIMRUNTIME), shellescape(v:progpath),
        \ shellescape(l:home . '/rc'), a:file, shellescape(l:home . '/run.vim')))
  if !filereadable(l:out)
    call TNote(join(readfile(l:home . '/log'))[-1500:])
  endif
  let l:got = filereadable(l:out) ? json_decode(readfile(l:out)[0]) : repeat(['no output'], len(a:exprs)) + [['Error detected: no output']]
  call TEqual(filter(copy(l:got[-1]), 'v:val =~# "^E\\d\\+:\\|Error detected\\|Cavim"'), a:said, 'start ' . s:n . ': no errors')
  return l:got
endfunction

let s:on = ['&filetype', '&omnifunc', '&indentexpr !=# ""', 'exists("b:current_syntax") ? b:current_syntax : ""', 'len(cavim#lsp#buffer_uri()) > 0']

" --- nothing there --------------------------------------------------------------------
let s:r = s:start({}, 'top.sv', [], s:on + ['cavim#others#report()', 'maparg("<Tab>", "i", 0, 1).buffer'])
let s:plain = s:r[0:4]
call TEqual(s:r[0:1], ['systemverilog', 'g:LspOmniFunc'], 'without other plugins')
call TEqual(s:r[5:6], [[], 0], 'nothing to report, no mapping more')

" --- the filetype ---------------------------------------------------------------------
let s:taker = {
      \ '.vim/filetype.vim': ['if exists("did_load_filetypes")', '  finish', 'endif', 'augroup filetypedetect',
      \   '  au! BufNewFile,BufRead *.v,*.vh,*.sv,*.svh setfiletype verilog_systemverilog', 'augroup END'],
      \ '.vim/ftplugin/verilog_systemverilog.vim': ['if exists("b:did_ftplugin")', '  finish', 'endif', 'let b:did_ftplugin = 1',
      \   'setlocal omnifunc=Theirs', 'let b:undo_ftplugin = "setlocal fo<"'],
      \ '.vim/indent/verilog_systemverilog.vim': ['if exists("b:did_indent")', '  finish', 'endif', 'let b:did_indent = 1', 'setlocal indentexpr=Theirs()'],
      \ '.vim/syntax/verilog_systemverilog.vim': ['let b:current_syntax = "verilog_systemverilog"'],
      \ }
let s:indent = ['&indentexpr =~# "Theirs"', 'join(cavim#others#report())']
let s:r = s:start(s:taker, 'top.sv', [], s:on + s:indent)
call TEqual(s:r[0:4], s:plain, 'verilog_systemverilog: the .sv file is as without that plugin')
call TEqual(s:r[5], 0, 'and its indent is not in the way')
call TMatch(s:r[6], 'set back to verilog/systemverilog from: verilog_systemverilog', ':CvInfo tells')
let s:r = s:start(s:taker, 'x.v', ['edit y.svh', 'let g:second = &filetype', 'edit z.py', 'let g:third = &filetype', 'edit! #1'],
      \ ['&filetype', 'g:second', 'g:third'])
call TEqual(s:r[0:2], ['verilog', 'systemverilog', 'python'], 'new files too; other files are not touched')
let s:r = s:start({'.vimrc': ['autocmd BufRead,BufNewFile *.v,*.sv set filetype=verilog_systemverilog']}, 'top.sv', ['edit new.v', 'let g:second = &filetype', 'edit top.sv'], ['&filetype', 'g:second'])
call TEqual(s:r[0:1], ['systemverilog', 'verilog'], 'the same from ~/.vimrc')
let s:r = s:start({'.vim/ftdetect/v_sv.vim': ['au! BufNewFile,BufRead *.v,*.vh,*.sv,*.svh setfiletype verilog_systemverilog']}, 'a.vh', [], ['&filetype'])
call TEqual(s:r[0], 'verilog', 'and *.vh, which Vim does not know')
let s:r = s:start(extend({'.vimrc': ['let g:cavim = {"filetypes": ["verilog_systemverilog", "verilog", "systemverilog"]}']}, s:taker), 'top.sv', [], ['&filetype'])
call TEqual(s:r[0], 'verilog_systemverilog', 'a name in g:cavim.filetypes stays')
let s:r = s:start({'.vimrc': ['autocmd BufRead,BufNewFile *.sv set filetype=verilog']}, 'top.sv', [], ['&filetype'])
call TEqual(s:r[0], 'verilog', 'verilog for a .sv file, by the user: stays')

" --- another copy of the LSP client, and vim-lsp ------------------------------------------
let s:copy = ['vim9script', 'if get(g:, "loaded_lsp", false)', '  finish', 'endif', 'g:loaded_lsp = true', 'g:theirs = 1',
      \ 'def g:LspAddServer(l: list<dict<any>>)', 'enddef', 'def g:LspOptionsSet(o: dict<any>)', 'enddef']
let s:run = ['call timer_start(0, {-> 0})', 'let s:i = 0', 'while s:i < 300 && !get(cavim#lsp#server(), "ready", 0)', '  sleep 50m', '  let s:i += 1', 'endwhile']
for s:where in ['.vim/pack/mine/start/lsp', '.vim/pack/mine/opt/lsp', '.vim']
  let s:r = s:start({s:where . '/plugin/lsp.vim': s:copy, s:where . '/autoload/lsp/lspserver.vim': [],
        \ s:where . '/autoload/lsp/lsp.vim': ['vim9script', 'g:theirs = 2']}, 'top.sv', s:run,
        \ ['get(g:, "theirs", 0)', 'get(cavim#lsp#server(), "ready", 0) ? 1 : 0', 'join(cavim#others#report())'])
  call TEqual(s:r[0:1], [0, 1], 'yegappan/lsp in ' . s:where . ': ours is the one that runs')
  call TMatch(s:r[2], 'yegappan/lsp in \~/' . escape(s:where, '.') . '/\= is not used', s:where . ': :CvInfo tells')
endfor
let s:r = s:start({'.vim/plugin/lsp.vim': ['let g:lsp_loaded = 1', 'command! LspHover let g:theirs = 1', 'command! LspAddTree let g:theirs = 1'],
      \ '.vim/autoload/lsp/capabilities.vim': ['function! lsp#capabilities#theirs() abort', '  return 7', 'endfunction']}, 'top.sv', s:run,
      \ ['execute("command LspHover") =~# "theirs"', 'exists(":LspAddTree")', 'lsp#capabilities#theirs()', 'get(cavim#lsp#server(), "ready", 0) ? 1 : 0'])
call TEqual(s:r[0:3], [0, 2, 7, 1], 'vim-lsp: :LspHover is ours, the rest of it works')
let s:r = s:start({'.vimrc': ['let g:lsp_options = {"hoverInPreview": v:true}']}, 'top.sv', [], ['LspOptionsGet().hoverInPreview'])
call TEqual(s:r[0], v:true, 'g:lsp_options of ~/.vimrc is read')

for s:enc in ['cp936', 'euc-cn']
  let s:r = s:start({'.vimrc': ['set encoding=' . s:enc]}, 'top.sv', [], ['&encoding'],
        \ ["[Cavim] the LSP client does not load with 'encoding' " . s:enc . ': delete "set encoding=..." from ~/.vimrc'])
  call TEqual(s:r[0], s:enc, 'started with ' . s:enc . ', and told the reason')
endfor

" --- menus and checks -----------------------------------------------------------------------
let s:many = ['command! ALEInfo let g:x = 1', 'let g:loaded_syntastic_plugin = 1', 'let g:did_coc_loaded = 1', 'let g:asyncomplete_loaded = 1',
      \ 'let g:acp = 0', 'command! AcpLock let g:acp += 1', 'command! AcpUnlock let g:acp -= 1',
      \ 'command! MUcompleteAutoOn call MuOn()', 'command! MUcompleteAutoOff autocmd! MUcompleteAuto', 'let g:mu = 0',
      \ 'function! MuOn() abort', '  augroup MUcompleteAuto', '    autocmd!', '    autocmd TextChangedI * let g:mu += 1', '  augroup END', 'endfunction', 'MUcompleteAutoOn',
      \ 'command! NeoComplCacheLock let b:locked = 1',
      \ 'let g:AutoPairs = {"(": ")", "''": "''", "`": "`", "```": "```", "\"": "\""}', 'command! DelimitMateReload let b:reloaded = 1']
let s:vars = ['[get(b:, "ale_enabled", -1), get(b:, "syntastic_mode", ""), get(b:, "coc_enabled", -1), get(b:, "asyncomplete_enable", -1)]',
      \ '[g:acp, exists("#MUcompleteAuto#TextChangedI"), get(b:, "locked", 0)]',
      \ 'sort(keys(get(b:, "AutoPairs", {})))', '[get(b:, "delimitMate_quotes", ""), get(b:, "reloaded", 0)]']
let s:r = s:start({'.vim/plugin/many.vim': s:many}, 'top.sv', ['doautocmd TextChangedI'], s:vars + ['g:mu', 'join(cavim#others#report())'])
call TEqual(s:r[0], [0, 'passive', 0, 0], 'their switches are off in an RTL file')
call TEqual(s:r[1], [1, 0, 1], 'and the ones without a switch for the buffer')
call TEqual(s:r[2:3], [['"', '('], ['"', 1]], "' and ` are no pairs")
call TEqual(s:r[4], 0, 'no second menu while typing')
for s:name in ['ALE', 'Syntastic', 'coc.nvim', 'asyncomplete', 'AutoComplPop', 'MUcomplete', 'neocomplcache']
  call TMatch(s:r[5], s:name, ':CvInfo names ' . s:name)
endfor
let s:r = s:start({'.vim/plugin/many.vim': s:many}, 'top.sv', ['edit notes.txt', 'doautocmd TextChangedI'], s:vars + ['g:mu > 0'])
call TEqual(s:r[0:4], [[-1, '', -1, -1], [0, 1, 0], [], ['', 0], 1], 'another file keeps all of them')
let s:r = s:start({'.vim/plugin/many.vim': s:many}, 'top.sv', ['edit notes.txt', 'edit top.sv'], s:vars)
call TEqual(s:r[1], [1, 0, 1], 'back in the RTL file: off again, once')
let s:r = s:start({'.vim/plugin/many.vim': s:many, '.vimrc': ['let g:cavim = {"quiet_others": 0}']}, 'top.sv', [], s:vars + ['cavim#others#report()'])
call TEqual(s:r[0:4], [[-1, '', -1, -1], [0, 1, 0], [], ['', 0], []], 'quiet_others = 0: left alone')
let s:r = s:start({'.vim/plugin/many.vim': s:many, '.vimrc': ['autocmd BufRead * let b:ale_enabled = 1']}, 'top.sv', [], s:vars)
call TEqual(s:r[0][0], 1, 'a value the user has set stays')

" --- <CR> and <Tab> ----------------------------------------------------------------------------
function! s:typed(maps, keys) abort
  let l:r = s:start({'.vim/plugin/maps.vim': a:maps}, 'top.sv', ['%delete _', 'setlocal indentexpr=', 'call feedkeys(' . a:keys . ', "xt")'], ['getline(1, "$")'])
  return l:r[0]
endfunction
call TEqual(s:typed([], '"ibegin\<CR>x\<Esc>"'), ['begin', 'x'], '<CR> as ever')
let s:end = ['function! Fin() abort', '  return getline(line(".") - 1) =~# "begin$" ? "end\<C-o>O" : ""', 'endfunction']
call TEqual(s:typed(s:end + ['imap <silent> <script> <SID>(app) <C-R>=Fin()<CR>', 'imap <script> <silent> <CR> <CR><SID>(app)'], '"ibegin\<CR>x\<Esc>"'),
      \ ['begin', 'x', 'end'], '<CR> of vim-endwise runs')
call TEqual(s:typed(s:end + ['inoremap <Plug>(app) <C-R>=Fin()<CR>', 'imap <CR> <CR><Plug>(app)'], '"ibegin\<CR>x\<Esc>"'),
      \ ['begin', 'x', 'end'], 'a <CR> that maps again and starts with itself')
call TEqual(s:typed(['inoremap <expr> <CR> pumvisible() ? "\<lt>C-y>" : "\<lt>CR>// "'], '"ia\<CR>x\<Esc>"'), ['a', '// x'], 'an <expr> mapping')
" auto-pairs wraps the mapping it finds in one that does not map again.
let s:pairs = ['autocmd BufEnter * call Wrap()', 'function! Wrap() abort', '  if exists("b:wrapped")', '    return', '  endif', '  let b:wrapped = 1',
      \ '  let l:old = maparg("<CR>", "i", 0, 1)', '  execute "inoremap <buffer> <expr> <script> <SID>Old" l:old.rhs',
      \ '  inoremap <script> <buffer> <silent> <CR> <SID>Old<C-R>=Ret()<CR>', 'endfunction',
      \ 'function! Ret() abort', '  let g:ret = get(g:, "ret", 0) + 1', '  return ""', 'endfunction']
call TEqual(s:typed(s:pairs, '"ibegin\<CR>x\<Esc>"'), ['begin', 'x'], 'wrapped by auto-pairs')
call TEqual(s:typed(s:pairs + s:end + ['inoremap <CR> <CR><C-R>=Fin()<CR>'], '"ibegin\<CR>x\<Esc>"'), ['begin', 'x', 'end'], 'wrapped, with a <CR> behind it')

call TEqual(s:typed(['imap <Tab> <Plug>Super', 'inoremap <Plug>Super <C-R>="S"<CR>'], '"ia\<Tab>b\<Esc>"'), ['aSb'], '<Tab> of Supertab')
let s:tab = ['imap <Tab> <Plug>Super', 'inoremap <Plug>Super <C-R>="S"<CR>']
let s:fields = '"i\<Cmd>call vsnip#anonymous(''a$1 b$2 c'')\<CR>\<Tab>Q\<Esc>"'
let s:r = [s:typed([], s:fields), s:typed(s:tab, s:fields)]
call TEqual(s:r[0], ['a bQ c'], 'a snippet and its second field')
call TEqual(s:r[1], s:r[0], 'the next field of a snippet comes before the <Tab> of Supertab')

" --- signs, Python ---------------------------------------------------------------------------------
let s:r = s:start({'.vim/plugin/gitgutter.vim': ['let g:loaded_gitgutter = 1'],
      \ '.vim/plugin/UltiSnips.vim': ['if !has("python3") && !get(g:, "UltiSnipsNoPythonWarning", 0)', '  autocmd VimEnter * botright new', 'endif'],
      \ '.vim/plugin/youcompleteme.vim': ['if exists("g:loaded_youcompleteme") || has("python3")', '  finish', 'endif', 'echomsg "Error detected: YouCompleteMe unavailable"']},
      \ 'top.sv', [], ['cavim#extras#state("vim-signify")', 'winnr("$")', 'join(cavim#others#report())'])
call TEqual(s:r[0:1], ['user', 1], 'one plugin for the signs of git, no window at the start')
if !has('python3')
  call TMatch(s:r[2], 'UltiSnips is off.*YouCompleteMe is off', ':CvInfo tells why these do nothing')
endif

" --- the launcher: cavim --alone, and cavim-doctor --------------------------------------------------
let s:libexec = isdirectory(s:bundle) ? s:bundle . '/libexec' : fnamemodify(resolve(exepath('cavim-doctor')), ':h')
let s:inst = s:tmp . '/inst'
for s:d in ['bin', 'libexec', 'vim/bin', 'vim/share', 'home']
  call mkdir(s:inst . '/' . s:d, 'p')
endfor
call system(printf('cp -r %s %s && ln -s %s %s', shellescape(s:tmp . '/vim'), shellescape(s:inst . '/vim/share/vim'),
      \ shellescape($VIMRUNTIME), shellescape(s:inst . '/vim/share/vim/vim92')))
for s:f in ['vim-run', 'display-check', 'cavim-doctor']
  call writefile(readfile(s:libexec . '/' . s:f), s:inst . '/libexec/' . s:f)
  call setfperm(s:inst . '/libexec/' . s:f, 'rwxr-xr-x')
endfor
call system('ln -s ../libexec/vim-run ' . shellescape(s:inst . '/bin/cavim'))
" (No window: without the -g of the launcher.  A Vim of the system does not read $VIM/vimrc by itself.)
call writefile(['#!/bin/sh', 'case "$*" in *--remote-expr*) exit 0 ;; esac', '[ "$1" = -g ] && shift',
      \ 'case "$*" in *" -u "*) ;; *) set -- -N -u ' . shellescape(s:inst . '/rc') . ' "$@" ;; esac',
      \ 'exec ' . shellescape(v:progpath) . ' "$@"'], s:inst . '/vim/bin/vim')
call setfperm(s:inst . '/vim/bin/vim', 'rwxr-xr-x')
call writefile(['source $VIM/vimrc', 'if filereadable(expand("~/.vimrc"))', '  source ~/.vimrc', 'endif'], s:inst . '/rc')
call mkdir(s:inst . '/home/.vim/plugin', 'p')
call mkdir(s:inst . '/home/.vim/pack/mine/start/lsp/autoload/lsp', 'p')
call writefile([], s:inst . '/home/.vim/pack/mine/start/lsp/autoload/lsp/lspserver.vim')
call writefile(['let g:from_vimrc = 1'], s:inst . '/home/.vimrc')
call writefile(['let g:from_plugin = 1', 'command! AcpLock let g:locked = 1', 'command! AcpUnlock let g:locked = 0'], s:inst . '/home/.vim/plugin/theirs.vim')
function! s:launch(args) abort
  let l:out = tempname()
  call writefile(['call writefile([json_encode([exists("g:from_vimrc"), exists("g:from_plugin"), exists("*LspAddServer"), exists("g:loaded_cavim"), &filetype, &number, exists("g:cavim_gui"), &compatible])], ' . string(l:out) . ')', 'qall!'], l:out . '.vim')
  let l:said = system(printf('cd %s && DISPLAY=:7 HOME=%s timeout 60 %s %s -i NONE -X --not-a-term -S %s top.sv </dev/null', shellescape(s:rtl),
        \ shellescape(s:inst . '/home'), shellescape(s:inst . '/bin/cavim'), a:args, shellescape(l:out . '.vim')))
  return filereadable(l:out) ? json_decode(readfile(l:out)[0]) : [l:said]
endfunction
call TEqual(s:launch(''), [1, 1, 1, 1, 'systemverilog', 1, 1, 0], 'cavim: with ~/.vimrc and ~/.vim')
call TEqual(s:launch('--alone'), [0, 0, 1, 1, 'systemverilog', 1, 1, 0], 'cavim --alone: without them, all of Cavim')
call writefile(['call NoSuchFunction()'], s:inst . '/home/.vim/plugin/wrong.vim')
let s:doctor = system(printf('DISPLAY=:7 HOME=%s %s 2>&1', shellescape(s:inst . '/home'), shellescape(s:inst . '/libexec/cavim-doctor')))
call TMatch(s:doctor, '\[ok\]   your plugins: off in RTL files, Cavim does this there: AutoComplPop\n', 'cavim-doctor names what is off')
call TMatch(s:doctor, '\[ok\]   your plugins: yegappan/lsp in \~/.vim/pack/mine/start/lsp/\= is not used: Cavim has its own\n', 'and the other LSP client')
call TMatch(s:doctor, '\[warn\] errors during startup (check \~/.vimrc and \~/.vim; cavim --alone starts without them):\n.*E117', 'an error of a plugin: how to go on')

call TDone('test_other_plugins')

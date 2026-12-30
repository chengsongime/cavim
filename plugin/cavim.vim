" Cavim — plugin entry: commands, autocmds, startup.
"
" Requires Vim 9.x and yegappan/lsp (the client plugin; installed under
" ~/.vim/pack/plugins/opt/lsp).

if exists('g:loaded_cavim')
  finish
endif
let g:loaded_cavim = 1
" A copy installed under the old name must not load a second time.
let s:old = globpath(&runtimepath, 'plugin/lazyverilog.vim', 0, 1)
if exists('g:loaded_lazyverilog_gvim') || !empty(s:old)
  echohl WarningMsg
  echomsg '[Cavim] the old lazyverilog-gvim is installed too; remove it'
        \ . (empty(s:old) ? '' : ': ' . fnamemodify(s:old[0], ':h:h'))
  echohl None
endif
if exists('g:loaded_lazyverilog_gvim')
  finish
endif
let g:loaded_lazyverilog_gvim = 1

if v:version < 900
  echohl WarningMsg
  echomsg '[Cavim] requires Vim 9.0 or newer'
  echohl None
  finish
endif

" Load the LSP client if the user has not already done so.  In the bundle it is the
" copy beside this plugin ($VIM/vimrc has loaded it), never one of ~/.vim, which
" lacks our changes.  Once more where it reads settings of ~/.vimrc, and after
" vim-lsp, which has seven commands of the same names (:LspHover).
let s:beside = expand('<sfile>:p:h:h:h:h') . '/opt/lsp'
if filereadable(s:beside . '/plugin/lsp.vim')
  if index(split(&runtimepath, ','), s:beside) < 0
    let &runtimepath .= ',' . s:beside
  endif
  if !exists('*LspAddServer') || exists('g:lsp_loaded') || exists('g:lsp_options') || exists('g:lsp_servers')
    unlet! g:loaded_lsp
    execute 'source' fnameescape(s:beside . '/plugin/lsp.vim')
  endif
elseif !exists('*LspAddServer')
  try
    packadd lsp
  catch
  endtry
endif
" Entries of its gvim menus that this server has no answer to: only an error.
for s:entry in ['Lsp.Goto.Declaration', 'Lsp.Goto.Implementation', 'Lsp.Goto.TypeDef',
      \ 'Lsp.Outgoing\ Calls', 'Lsp.Incoming\ Calls', 'PopUp.Lsp.Go\ to\ Declaration']
  execute 'silent! aunmenu' s:entry
endfor

" *.v is always Verilog here.  Without this Vim guesses from the contents:
" a defines-only file becomes filetype "v" and one starting with (* attr *)
" becomes "coq", so it gets no highlighting and no LSP.
if !exists('g:filetype_v')
  let g:filetype_v = 'verilog'
endif

" ":filetype on" before this directory was added to 'runtimepath' has not read
" it, and Vim knows no *.vh by itself: such a header would have no LSP.
if !exists('#cavim_ftdetect')
  runtime ftdetect/cavim.vim
endif

highlight default CavimInactive ctermfg=DarkGray guifg=#808080
augroup cavim
  autocmd!
  autocmd FileType qf call cavim#qf#attach()
  autocmd WinLeave,BufWinLeave * if &buftype ==# 'quickfix' | call cavim#qf#close() | endif
  autocmd ColorScheme * highlight default CavimInactive ctermfg=DarkGray guifg=#808080
  autocmd BufEnter,TextChanged,InsertLeave *.sv,*.v call cavim#preproc#schedule(bufnr('%'))
  autocmd BufEnter *.svh,*.vh call cavim#preproc#schedule(bufnr('%'))
  autocmd TextChanged,InsertLeave,BufWritePost *.svh,*.vh call cavim#preproc#refresh_all()
  autocmd BufWritePost * if cavim#preproc#is_filelist(expand('<afile>'))
        \ | call cavim#preproc#filelist(expand('<afile>:p')) | endif
  autocmd User LspAttached call cavim#lsp#remember_server()
  autocmd FocusGained,ShellCmdPost * call cavim#lsp#refresh_files_soon()
  autocmd FileChangedShellPost *.sv,*.svh,*.v,*.vh,*.vi,*.vinc,*.vlib,*.f,*.vf,cavim.toml,lazyverilog.toml call cavim#lsp#refresh_files_soon()
  autocmd User FugitiveChanged call cavim#lsp#refresh_files_soon()
  autocmd User LspDiagsUpdated call cavim#inlay#on_diags() | call cavim#diagline#updated() | call cavim#ui#status_changed()
  autocmd InsertLeave *.sv,*.svh,*.v,*.vh call cavim#diagline#insert_left()
  autocmd CursorMoved *.sv,*.svh,*.v,*.vh call cavim#diagline#moved()
  " Vim calls every *.h a C header (no :setfiletype: it has done so by now).
  autocmd BufRead *.h if cavim#ftdetect#verilog_header() | set filetype=verilog | endif
  " Before the next: another plugin may have given these files a name of its own.
  autocmd BufNewFile,BufRead *.sv,*.svh,*.v,*.vh,*.vi,*.vinc,*.vlib call cavim#others#filetype()
  autocmd FileType verilog,systemverilog call cavim#attach_buffer()
  autocmd BufEnter *.sv,*.svh,*.v,*.vh call cavim#tree#sync()
  autocmd BufEnter,FocusGained *.sv,*.svh,*.v,*.vh call cavim#profile#check()
  autocmd TextChanged,BufEnter,InsertLeave *.sv,*.svh,*.v,*.vh call cavim#inlay#changed(bufnr('%'))
  autocmd BufWinEnter *.sv,*.svh,*.v,*.vh
        \ if index(cavim#config().filetypes, &filetype) >= 0
        \ | call cavim#fold#setup_window() | endif
  autocmd BufWritePre *.sv,*.svh,*.v,*.vh call cavim#on_will_save()
  autocmd CompleteDone *.sv,*.svh,*.v,*.vh call cavim#inst#complete_done()
  autocmd BufWritePost cavim.toml,lazyverilog.toml call cavim#config_changed(expand('<afile>:p'))
  autocmd VimEnter * call s:start_hint()
augroup END

" Vim without a file: where everything is.  (Not where a session or another plugin
" has filled the window, and not without the intro.)
function! s:start_hint() abort
  if !argc() && empty(bufname()) && empty(&buftype) && !&modified && line2byte('$') < 0 && winnr('$') == 1
        \ && &shortmess !~# 'I'
    call cavim#ui#hint(':cv lists all commands, :help cavim tells how to start')
  endif
endfunction

" Vim's own CTRL-@ in insert mode types the last text once more and leaves the mode:
" CTRL-Space is the completion key in RTL files and must do no harm in others.
for s:key in ['<C-@>', '<C-Space>']
  if empty(maparg(s:key, 'i')) && empty(mapcheck(s:key, 'i'))
    execute 'inoremap' s:key '<Ignore>'
  endif
endfor

" Names: Cv + object + variant; what each does is in autoload/cavim/commands.vim.
" A command that had another name before 2026-12-24 runs under both.  Those names
" are general ones that other plugins have too (:RtlTree of automatic-verilog):
" theirs stays, and is defined without an error when they load after this file.
" So ours come last, or when one is used before that (vim -c LintAll); then all of
" them, as :Connect alone would mean :ConnectGroup if only that was there.
let s:before = {}
function! s:renamed(old, new, attributes, command) abort
  execute 'command!' a:attributes a:new a:command
  let s:before[a:old] = a:attributes . ' ' . a:old . ' ' . a:command
endfunction
function! s:define_old() abort
  for [l:name, l:definition] in items(s:before)
    if exists(':' . l:name) != 2
      execute 'command' l:definition
    endif
  endfor
endfunction

" All the commands, to pick one from.
command! -bar -range Cv call cavim#commands#menu(<range>, <line1>, <line2>)

" :CvFormat [range]  — whole file without a range, selected lines with one.
call s:renamed('Format', 'CvFormat', '-range -bar',
      \ 'call cavim#cmd_format(<range>, <line1>, <line2>)')

command! -bar -nargs=? CvRename call cavim#rename#run(<q-args>)

call s:renamed('Lint', 'CvLint', '-bar -nargs=0',
      \ 'call cavim#lint#run(0)')
call s:renamed('LintAll', 'CvLintAll', '-bar -nargs=0',
      \ 'call cavim#lint#run(1)')
call s:renamed('LintChanged', 'CvLintChanged', '-bar -nargs=*',
      \ 'call cavim#lintdelta#run(''Changed'', <q-args>)')
call s:renamed('LintBaseline', 'CvLintBaseline', '-bar -nargs=0',
      \ 'call cavim#lintdelta#run(''Baseline'', <q-args>)')
call s:renamed('LintNew', 'CvLintNew', '-bar -nargs=*',
      \ 'call cavim#lintdelta#run(''New'', <q-args>)')
call s:renamed('LintReport', 'CvLintReport', '-bar -nargs=*',
      \ 'call cavim#lintdelta#run(''Report'', <q-args>)')

call s:renamed('RtlTree', 'CvTree', '-bar -nargs=? -bang -complete=customlist,cavim#complete_align',
      \ 'call cavim#lsp#browse(''cavim#tree#command'', 0, <q-args>)')
call s:renamed('RtlTreeElab', 'CvTreeElab', '-bar -nargs=? -complete=customlist,cavim#complete_align',
      \ 'call cavim#lsp#browse(''cavim#tree#command'', 2, <q-args>)')
call s:renamed('RtlTreeReverse', 'CvTreeReverse', '-bar -nargs=? -bang -complete=customlist,cavim#complete_align',
      \ 'call cavim#lsp#browse(''cavim#tree#command'', 1, <q-args>)')

call s:renamed('Interface', 'CvInterface', '-bar -nargs=* -complete=customlist,cavim#interface#complete',
      \ 'call cavim#interface#command(<q-args>)')
call s:renamed('Connect', 'CvConnect', '-bar -nargs=*',
      \ 'call cavim#connect#command(<q-args>)')
call s:renamed('ExportGroup', 'CvConnectExport', '-bar -nargs=* -complete=customlist,cavim#group#complete',
      \ 'call cavim#group#route(<q-args>, 1)')
call s:renamed('ConnectGroup', 'CvConnectGroup', '-bar -nargs=* -complete=customlist,cavim#group#complete',
      \ 'call cavim#group#command(<q-args>)')
call s:renamed('CvCheckGroup', 'CvConnectCheck', '-bar -nargs=* -complete=customlist,cavim#group#complete',
      \ 'call cavim#group#route(<q-args>, 0, 1)')
call s:renamed('ConnectUndo', 'CvUndo', '-bar -nargs=0',
      \ 'call cavim#connect#undo()')

command! -bar -nargs=? CvDriver call cavim#lsp#browse('cavim#trace#run', 'driver', <q-args>)
command! -bar -nargs=? CvLoad call cavim#lsp#browse('cavim#trace#run', 'load', <q-args>)
command! -bar -nargs=? CvTrace call cavim#lsp#browse('cavim#trace#run', 'trace', <q-args>)
command! -bar -nargs=? CvCone call cavim#lsp#browse('cavim#trace#run', 'cone', <q-args>)
call s:renamed('CvReg', 'CvConeReg', '-bar -nargs=?',
      \ 'call cavim#lsp#browse(''cavim#trace#run'', ''reg'', <q-args>)')
command! -bar -nargs=0 CvMacro call cavim#lsp#browse('cavim#preproc#show', 0)
command! -bar -nargs=0 CvMacroDef call cavim#lsp#browse('cavim#preproc#show', 1)
command! -bar -nargs=? CvWidth call cavim#lsp#browse('cavim#width#show', <q-args>, 0)
command! -bar -bang -nargs=? -complete=customlist,cavim#inst#complete CvImpact call cavim#lsp#browse('cavim#impact#run', <q-args>, <bang>0)
command! -bar -nargs=? -complete=customlist,cavim#inst#complete CvUpdate call cavim#update#run(<q-args>)
command! -bar -nargs=0 CvAutoWire call cavim#codeaction#autowire()
command! -bar -range CvAction
      \ call cavim#codeaction#command(<range>, <line1>, <line2>)
" EDA tools (VCS / SpyGlass run in the background; results in quickfix).
command! -nargs=* Vcs call cavim#eda#vcs(<q-args>)
command! -nargs=? -complete=file VcsLog call cavim#eda#vcs_log(<q-args>)
command! -nargs=? -complete=customlist,cavim#eda#complete_goal SpyGlass call cavim#eda#spyglass(<q-args>)
call s:renamed('SpyGlassReport', 'SpyGlassLog', '-nargs=? -complete=file',
      \ 'call cavim#eda#spyglass_report(<q-args>)')
command! -nargs=* -complete=customlist,cavim#extras#complete_new_args CvNew call cavim#extras#new_command(<q-args>)
call s:renamed('CvToml', 'CvProjectNew', '-bar -nargs=? -complete=dir',
      \ 'call cavim#toml#command(<q-args>)')
call s:renamed('CvProfile', 'CvProjectSwitch', '-bar -nargs=? -complete=customlist,cavim#profile#complete',
      \ 'call cavim#profile#command(<q-args>)')
command! -bar -nargs=* -complete=customlist,cavim#profile#complete CvProject call cavim#profile#project(<f-args>)
command! -bar -nargs=0 CvQf call cavim#qf#source()
command! -bar -nargs=0 CvEdaDetail call cavim#eda#detail()
command! -nargs=1 -complete=customlist,cavim#complete_eda_tool CvStop
      \ call cavim#eda#stop(<q-args>)
command! -nargs=* -complete=file Verdi call cavim#verdi#open(<q-args>)
command! -bar -range -nargs=? CvWave call cavim#wave#command(<q-args>, <range>, <line1>, <line2>)
command! -bar -nargs=? CvWaveFsm call cavim#wave#batch('', 0, 0, <q-args>)
command! -bar -nargs=1 CvWaveGroup call cavim#wave#batch(<q-args>, 0, 0)
command! -nargs=+ VerdiTcl call cavim#verdi#tcl(<q-args>)
command! -bar -nargs=0 VerdiClose call cavim#verdi#close()
call s:renamed('CvRescan', 'CvProjectRescan', '-bar -nargs=0',
      \ 'call cavim#rescan()')
command! -nargs=? -complete=file CvProjectAdd call cavim#eda#add_file(<q-args>)
command! -bar -nargs=0 CvInfo call cavim#info()
command! -bar -range -nargs=+ CvSeq call cavim#seq#command(<line1>, <line2>, <q-args>)
command! -bar -bang -nargs=0 CvPath call cavim#lsp#browse('cavim#instpath#command', <bang>0)
command! -bar -nargs=0 CvOutline call cavim#lsp#browse('cavim#nav#outline')
call s:renamed('Inst', 'CvInst', '-nargs=* -complete=customlist,cavim#inst#complete',
      \ 'call cavim#inst#command(<q-args>)')
command! -bar -nargs=0 CvFav call cavim#fav#toggle()
call s:renamed('CvFavs', 'CvFavList', '-bar -nargs=?',
      \ 'call cavim#fav#list(<q-args>)')

augroup cavim
  execute 'autocmd CmdUndefined' join(sort(keys(s:before)), ',') 'call s:define_old()'
  autocmd VimEnter * call s:define_old()
augroup END
if v:vim_did_enter
  call s:define_old()
endif

" Type and complete the commands above in lowercase (:cvformat, :cvinfo).
call cavim#cmdline#setup()

" Bundled general-purpose plugins (autoload/cavim/extras.vim).
call cavim#extras#load()

" Register the server and start the client now.  If yegappan/lsp is missing,
" leave a single message; the plugin's own commands stay defined but will
" report "no Cavim LSP client attached".
let s:client = exists('*LspAddServer')
if s:client && &encoding !=# 'utf-8'
  " Its scripts are UTF-8: with a Chinese 'encoding' they stop with E696, some
  " of them only when they are first used.  ($VIM/vimrc has loaded these before
  " ~/.vimrc changed it: the corners of a frame, which stop them, are asked too.)
  try
    call LspOptionsGet()
    call eval("['\xe2\x94\x80', '\xe2\x94\x82', '\xe2\x95\xad', '\xe2\x95\xae', '\xe2\x95\xaf', '\xe2\x95\xb0']")
  catch
    let s:client = 0
  endtry
endif
if s:client
  call cavim#setup()
else
  echohl WarningMsg
  if &encoding !=# 'utf-8' && (filereadable(s:beside . '/autoload/lsp/options.vim')
        \ || !empty(globpath(&packpath, 'pack/*/*/lsp/autoload/lsp/options.vim', 0, 1)))
    echomsg "[Cavim] the LSP client does not load with 'encoding' " . &encoding
          \ . ': delete "set encoding=..." from ~/.vimrc'
  else
    echomsg '[Cavim] yegappan/lsp not found; install it under '
          \ . '~/.vim/pack/plugins/opt/lsp (see docs/MANUAL.md)'
  endif
  echohl None
endif

" vim: tabstop=8 shiftwidth=2 softtabstop=2 noexpandtab

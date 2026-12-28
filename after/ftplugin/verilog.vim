" cavim: *.v files get the SystemVerilog matchit pairs (class,
" fork/join_*, interface, package, property, covergroup, ...); the Verilog
" ftplugin only knows 13.  'filetype' stays verilog.
" ftplugin/systemverilog.vim sources ftplugin/verilog.vim (and so this file)
" again: b:cv_sv_ftplugin stops the recursion.
if &filetype ==# 'verilog' && !exists('b:cv_sv_ftplugin')
  let b:cv_sv_ftplugin = 1
  let s:did = get(b:, 'did_ftplugin', 1)
  unlet! b:did_ftplugin
  runtime ftplugin/systemverilog.vim
  let b:did_ftplugin = s:did
  unlet b:cv_sv_ftplugin
endif

" The rest once, for both file types.
if exists('b:cv_sv_ftplugin')
  finish
endif

" Vim's file dialogs (File > Open, :browse) list *.v only: no .sv file is seen.
if get(b:, 'browsefilter', 'Verilog Source') =~# '^Verilog Source'
  let b:browsefilter = "SystemVerilog (*.sv *.svh *.v *.vh)\t*.sv;*.svh;*.v;*.vh\n"
        \ . "File lists (*.f)\t*.f\nAll Files (*)\t*\n"
endif

" Typed comments break where the project's lines end, not at the 78 of Vim's
" ftplugin (a 'textwidth' of the user's stays), and "/// " goes on as "/// ".
if &l:textwidth == 78 && &g:textwidth == 0
  let s:limit = cavim#toml#format_number(expand('%:p'), 'column_limit')
  if s:limit !=# ''
    let &l:textwidth = s:limit
  endif
endif
if &l:comments =~# '\%(^\|,\)://' && &l:comments !~# ':///'
  let &l:comments = substitute(&l:comments, '\%(^\|,\)\zs://', '://' . '/,://', '')
endif

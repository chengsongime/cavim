" The plugins of the user beside ours.  ~/.vim loads as in any Vim, and some
" plugins there want the same as Cavim: the filetype of *.v and *.sv, the
" completion menu, <CR> and <Tab>, checks of the file.  One menu, one check and a
" filetype that the rest of Cavim knows is what a buffer gets; other files keep
" theirs.  Everything here is done with the switches the plugins document.
" Option g:cavim.quiet_others = 0 leaves them alone (the filetype still counts).

if exists('g:autoloaded_cavim_others')
  finish
endif
let g:autoloaded_cavim_others = 1

" --- the filetype ---------------------------------------------------------------
" verilog_systemverilog.vim calls all of them "verilog_systemverilog"; then no
" completion, no server, no folds, nothing of Cavim.  Vim's own detection is before
" the ftdetect/ of a plugin, but not before a ~/.vim/filetype.vim, nor after an
" autocommand of ~/.vimrc, and it knows no *.vh.  Also other names that people give
" there, and "v" and "coq", which Vim or a plugin takes *.v for.
let s:foreign = '\c^\%(s\=v\|s\=vlog\|vlang\|coq\)$\|verilog\%(ams\)\@!'
let s:retyped = {}

function! cavim#others#filetype() abort
  let l:own = cavim#config().filetypes
  if empty(&filetype) || index(l:own, &filetype) >= 0 || &filetype !~# s:foreign
    return
  endif
  let l:ext = expand('<afile>:e')
  let l:type = l:ext =~# '^sv' ? 'systemverilog' : 'verilog'
  if index(l:own, l:type) < 0 || l:ext ==# 'v' && get(g:, 'filetype_v', 'verilog') !=# 'verilog'
    return
  endif
  let s:retyped[&filetype] = 1
  " (Without these two the settings and the indent of Vim are not loaded again.)
  unlet! b:did_ftplugin b:did_indent
  let &filetype = l:type
endfunction

" --- menus and checks -------------------------------------------------------------
" [name, is it there, buffer variable, value, what is off]
let s:switches = [
      \ ['ALE', 'exists(":ALEInfo") == 2', 'ale_enabled', 0],
      \ ['Syntastic', 'exists("g:loaded_syntastic_plugin")', 'syntastic_mode', 'passive'],
      \ ['coc.nvim', 'exists("g:did_coc_loaded")', 'coc_enabled', 0],
      \ ['coc.nvim', 'exists("g:did_coc_loaded")', 'coc_suggest_disable', 1],
      \ ['asyncomplete', 'exists("g:asyncomplete_loaded")', 'asyncomplete_enable', 0],
      \ ]

function! cavim#others#attach() abort
  call s:tab_keys()
  if !cavim#config().quiet_others
    return
  endif
  for [l:name, l:there, l:var, l:value] in s:switches
    if eval(l:there) && !has_key(b:, l:var)
      let b:[l:var] = l:value
    endif
  endfor
  " vim-auto-popmenu has mapped <CR>, <Tab> and <BS> of the buffer by now.
  if exists(':ApcDisable') == 2 && get(b:, 'apc_enable', 0)
    silent! ApcDisable
  endif
  " ' and ` are no pairs in Verilog: '0, 8'hff, `define.
  if exists('g:AutoPairs') && !exists('b:AutoPairs') && type(g:AutoPairs) == v:t_dict
    let b:AutoPairs = filter(copy(g:AutoPairs), {open -> open !~# "[`']"})
  endif
  if exists(':DelimitMateReload') == 2 && !exists('b:delimitMate_quotes')
    let b:delimitMate_quotes = '"'
    silent! DelimitMateReload
  endif
  augroup cavim_others
    autocmd! * <buffer>
    autocmd BufEnter <buffer> call s:hold()
    autocmd InsertEnter <buffer> if !s:fresh | call s:hold() | endif
    autocmd BufLeave <buffer> call s:release()
  augroup END
  call s:hold()
endfunction

" These have a switch for all buffers only, or one that works after their start.
function! s:stale(timer) abort
  let s:fresh = 0
endfunction
let s:held = {}
let s:fresh = 0  " looked at since Vim was idle: not on every line of ":g/x/normal A..."
function! s:hold() abort
  if !s:fresh
    let s:fresh = timer_start(0, function('s:stale'))
  endif
  if exists(':AcpLock') == 2 && !has_key(s:held, 'acp')
    let s:held.acp = 1
    silent! AcpLock
  endif
  if exists('#MUcompleteAuto') && exists(':MUcompleteAutoOff') == 2
    let s:held.mucomplete = 1
    silent! MUcompleteAutoOff
  endif
  for l:lock in ['NeoComplCacheLock', 'NeoCompleteLock']
    if exists(':' . l:lock) == 2
      execute 'silent!' l:lock
    endif
  endfor
endfunction

function! s:release() abort
  if has_key(s:held, 'acp')
    unlet s:held.acp
    silent! AcpUnlock
  endif
  if has_key(s:held, 'mucomplete')
    unlet s:held.mucomplete
    silent! MUcompleteAutoOn
  endif
endfunction

" --- keys ---------------------------------------------------------------------------
" Our <CR> is a mapping of the buffer and hides one of the user's or of a plugin
" (vim-endwise, delimitMate).  Where ours has nothing to do, theirs runs.

" The mapping of the user for a key, {} without one.
function! s:users(key, mode) abort
  " (:imap lists only the ones that start with this key; maplist() copies all.)
  if execute(a:mode . 'map ' . a:key) !~# '\n\S*\s\+' . a:key . '\s\+[*&]\=\%([^@*& ]\|\s\+[^@ ]\)'
    return {}
  endif
  let l:maps = filter(maplist(), {_, m -> m.lhs ==? a:key && !m.buffer
        \ && (m.mode =~# a:mode || a:mode ==# 'i' && m.mode ==# '!' || a:mode ==# 's' && m.mode =~# '[v ]')})
  return get(l:maps, 0, {})
endfunction

" The keys to type for key: itself, or '' with the user's mapping put in front of
" what is typed next.  (Not returned: another plugin may have wrapped our mapping
" in one of its own that does not map again.)
function! cavim#others#pass(key, mode) abort
  let l:plain = eval('"\' . a:key . '"')
  let l:map = s:users(a:key, a:mode)
  if empty(l:map) || l:map.rhs ==? '<Nop>'
    return empty(l:map) ? l:plain : ''
  endif
  let l:alias = '<Plug>(cavim-users-' . a:key[1 :]
  let l:new = extend(copy(l:map), {'lhs': l:alias, 'lhsraw': eval('"\' . l:alias . '"'), 'mode': a:mode})
  silent! unlet l:new.lhsrawalt
  " A mapping that starts with its own key types it, for Vim; under another name
  " it would come back here for ever.
  let l:starts = !l:map.noremap && !l:map.script && !l:map.expr && stridx(tolower(l:map.rhs), tolower(a:key)) == 0
  if l:starts
    let l:new.rhs = strpart(l:map.rhs, len(a:key))
  endif
  if !empty(l:new.rhs)
    call mapset(l:new)
    call feedkeys(l:new.lhsraw, 'mi')
  endif
  return l:starts ? l:plain : ''
endfunction

" <Tab> and <S-Tab> of the user (Supertab, SnipMate, a line in ~/.vimrc) stay, but
" the fields of a snippet or an instance that was just put in come first.
function! s:tab_keys() abort
  if cavim#extras#state('vim-vsnip') !=# 'loaded' || !cavim#config().extras.mappings
    return
  endif
  for l:key in ['<Tab>', '<S-Tab>']
    for l:mode in ['i', 's']
      let l:have = maparg(l:key, l:mode, 0, 1)
      if !empty(l:have) && !l:have.buffer && l:have.rhs !~# 'cavim#'
        execute printf('%snoremap <silent> <expr> <buffer> %s cavim#others#tab(%d, "%s")',
              \ l:mode, l:key, l:key ==# '<Tab>' ? 1 : -1, l:mode)
      endif
    endfor
  endfor
endfunction

function! cavim#others#tab(direction, mode) abort
  if !pumvisible()
    if cavim#extras#jumpable(a:direction)
      call feedkeys(a:direction > 0 ? "\<Plug>(vsnip-jump-next)" : "\<Plug>(vsnip-jump-prev)", 'mi')
      return ''
    elseif cavim#inst#jumpable(a:direction)
      return "\<Cmd>call cavim#inst#jump(" . a:direction . ")\<CR>"
    endif
  endif
  return cavim#others#pass(a:direction > 0 ? '<Tab>' : '<S-Tab>', a:mode)
endfunction

" --- for :CvInfo and cavim-doctor ------------------------------------------------------
" What was found and what is done about it, a line each.
function! cavim#others#report() abort
  let l:lines = []
  if cavim#config().quiet_others
    let l:off = []
    for [l:name, l:there; l:rest] in s:switches + [
          \ ['AutoComplPop', 'exists(":AcpLock") == 2', '', 0],
          \ ['MUcomplete', 'has_key(s:held, "mucomplete") || exists("#MUcompleteAuto")', '', 0],
          \ ['neocomplcache', 'exists(":NeoComplCacheLock") == 2', '', 0],
          \ ['neocomplete', 'exists(":NeoCompleteLock") == 2', '', 0],
          \ ['vim-auto-popmenu', 'exists(":ApcDisable") == 2', '', 0]]
      if eval(l:there) && index(l:off, l:name) < 0
        call add(l:off, l:name)
      endif
    endfor
    if !empty(l:off)
      call add(l:lines, 'off in RTL files, Cavim does this there: ' . join(l:off, ', '))
    endif
  endif
  if !empty(s:retyped)
    call add(l:lines, 'filetype set back to verilog/systemverilog from: ' . join(sort(keys(s:retyped)), ', '))
  endif
  let l:ours = !empty(getscriptinfo({'name': '/pack/cavim/opt/lsp/plugin/lsp\.vim$'}))
  for l:copy in s:clients()
    call add(l:lines, 'yegappan/lsp in ' . fnamemodify(l:copy, ':~') . (l:ours
          \ ? ' is not used: Cavim has its own' : ' lacks the changes of Cavim: remove it'))
  endfor
  if exists('g:lsp_loaded')
    call add(l:lines, 'vim-lsp is there too: :LspHover, :LspRename and five more are those of Cavim')
  endif
  if !has('python3')
    for [l:name, l:file] in [['UltiSnips', 'UltiSnips.vim'], ['YouCompleteMe', 'youcompleteme.vim']]
      if !empty(globpath(&runtimepath, 'plugin/' . l:file))
        call add(l:lines, l:name . ' is off: it needs Python, which this Vim does not have')
      endif
    endfor
  endif
  return l:lines
endfunction

" Copies of the LSP client in the directories of the user.
function! s:clients() abort
  let l:files = globpath(&runtimepath, 'autoload/lsp/lspserver.vim', 0, 1)
        \ + globpath(&packpath, 'pack/*/*/lsp/autoload/lsp/lspserver.vim', 0, 1)
  let l:dirs = uniq(sort(map(l:files, 'fnamemodify(v:val, ":p:h:h:h")')))
  return filter(l:dirs, {_, d -> d !~# '/pack/cavim/opt/lsp$'})
endfunction

" Cavim — public entry points, configuration, and lifecycle.
"
" Layout:
"   autoload/cavim.vim            this file: config, setup, :CvFormat
"   autoload/cavim/lsp.vim        JSON-RPC helpers, workspace edits
"   autoload/cavim/ui.vim         scratch buffers, previews, pickers
"   autoload/cavim/tree.vim       :CvTree / :CvTreeReverse
"   autoload/cavim/interface.vim  :CvInterface (pair + single views)
"   autoload/cavim/connect.vim    :CvConnect
"   autoload/cavim/lint.vim       :CvLint / :CvLintAll (quickfix)
"   autoload/cavim/codeaction.vim code actions, AutoWire, AutoFF

if exists('g:autoloaded_cavim')
  finish
endif
let g:autoloaded_cavim = 1

" ---------------------------------------------------------------------------
" Configuration
" ---------------------------------------------------------------------------

" Override any of these by setting g:cavim before the plugin loads
" (or call cavim#config_set({...}) at any time).
function! cavim#defaults() abort
  return {
        \ 'lsp_path': '',
        \ 'lsp_args': [],
        \ 'filetypes': ['systemverilog', 'verilog'],
        \ 'extensions': ['sv', 'svh', 'v', 'vh'],
        \ 'mappings': 1,
        \ 'lowercase_commands': 1,
        \ 'clock_domains': {},
        \ 'backspace_key': 1,
        \ 'auto_complete': 1,
        \ 'quiet_others': 1,
        \ 'comment_continue': 0,
        \ 'inst_complete': 1,
        \ 'inst_name': 'U_{MODULE}',
        \ 'inlay_hints': 1,
        \ 'inactive_highlight': 1,
        \ 'diag_virtual_text': 0,
        \ 'folding': 1,
        \ 'autowrite_workspace_edits': 1,
        \ 'qf_context': 3,
        \ 'lint_all_confirm_files': 2000,
        \ 'lint_baseline_dir': '',
        \ 'favorites_dir': '',
        \ 'auto_confirm': 0,
        \ 'root_markers': ['.git', '.hg', '.svn'],
        \ 'implicit_project': 'auto',
        \ 'implicit_project_exclude': [],
        \ 'eda': {
        \   'filelist': '',
        \   'filelist_flag': '-F',
        \   'top': '',
        \   'workdir': '',
        \   'save_before_run': 'ask',
        \   'open_quickfix': 1,
        \   'detail_popup': 1,
        \   'spyglass_show_info': 0,
        \   'vcs': 'vcs',
        \   'vcs_args': ['-full64', '-sverilog', '+lint=all,noNS', '-timescale=1ns/1ps'],
        \   'spyglass': 'spyglass',
        \   'spyglass_goal': 'lint/lint_rtl',
        \   'spyglass_prj': [],
        \   'spyglass_mthresh': 65536,
        \   'verdi': 'verdi',
        \   'verdi_args': ['-sv', '-nologo'],
        \   'wave_scope': {},
        \   'verdi_editor': '',
        \ },
        \ 'extras': {
        \   'enable': 1,
        \   'disable': [],
        \   'mappings': 1,
        \   'signify_max_bytes': 2000000,
        \   'new_file_template': 1,
        \   'banner_width': 80,
        \   'author': '',
        \ },
        \ 'rtltree': {
        \   'depth': 1,
        \   'align': 0,
        \   'path': 'project',
        \   'show_instance_name': v:null,
        \   'show_file': v:null,
        \ },
        \ }
endfunction

let s:nested_keys = ['rtltree', 'eda', 'extras']

" Settings made under the name used before the rename to Cavim
" (g:lazyverilog_gvim) keep working; g:cavim wins when both are set.
function! s:adopt_old_name() abort
  if !exists('g:cavim') && type(get(g:, 'lazyverilog_gvim', 0)) == v:t_dict
    let g:cavim = g:lazyverilog_gvim
  endif
endfunction

" The options, defaults filled in.  Asked for many times per key, so they are
" merged once per change of g:cavim (the user may set a key of it any time);
" the caller gets its own copy.
let s:merged = {}
let s:merged_from = v:null

function! cavim#config() abort
  call s:adopt_old_name()
  let l:user = get(g:, 'cavim', 0)
  if empty(s:merged) || type(l:user) != type(s:merged_from) || l:user !=# s:merged_from
    let s:merged = s:merge()
    let s:merged_from = deepcopy(l:user)
  endif
  return deepcopy(s:merged)
endfunction

" Option groups with a value that is not a dictionary, told once.
let s:told = {}

" At start-up a message waits for a key: after it then.
function! s:tell(msg) abort
  if v:vim_did_enter
    call cavim#ui#result(a:msg, 'WarningMsg')
  else
    execute 'autocmd VimEnter * ++once call cavim#ui#result(' . string(a:msg) . ", 'WarningMsg')"
  endif
endfunction

function! s:merge() abort
  let l:cfg = cavim#defaults()
  if exists('g:cavim') && type(g:cavim) == v:t_dict
    let l:nested = {}
    for l:k in s:nested_keys
      let l:nested[l:k] = l:cfg[l:k]
    endfor
    call extend(l:cfg, g:cavim)
    " Nested option groups merge key by key over their defaults.
    for l:k in s:nested_keys
      let l:user = get(g:cavim, l:k, {})
      let l:cfg[l:k] = l:nested[l:k]
      if type(l:user) == v:t_dict
        call extend(l:cfg[l:k], l:user)
        continue
      endif
      " A plain value: the defaults, but {'extras': 0} can only mean off.
      if l:k ==# 'extras' && empty(l:user)
        let l:cfg.extras.enable = 0
      endif
      if !has_key(s:told, l:k)
        let s:told[l:k] = 1
        call s:tell(printf('g:cavim.%s must be a dictionary%s', l:k,
              \ l:k ==# 'extras' ? ", e.g. {'enable': 0}" : '; ignored'))
      endif
    endfor
  endif
  return l:cfg
endfunction

" Merge user settings into g:cavim at runtime.
function! cavim#config_set(dict) abort
  call s:adopt_old_name()
  if !exists('g:cavim')
    let g:cavim = {}
  endif
  for l:item in items(a:dict)
    if index(s:nested_keys, l:item[0]) >= 0 && type(l:item[1]) == v:t_dict
      let l:cur = get(g:cavim, l:item[0], {})
      let g:cavim[l:item[0]] = extend(type(l:cur) == v:t_dict ? copy(l:cur) : {}, l:item[1])
    else
      let g:cavim[l:item[0]] = l:item[1]
    endif
  endfor
  if has_key(a:dict, 'inactive_highlight')
    call cavim#preproc#refresh_all(1)
  endif
  return cavim#config()
endfunction

function! cavim#lsp_path() abort
  let l:cfg = cavim#config()
  if !empty(l:cfg.lsp_path)
    return expand(l:cfg.lsp_path)
  endif
  if executable('lazyverilog-lsp')
    return exepath('lazyverilog-lsp')
  endif
  let l:fallback = expand('~/.local/bin/lazyverilog-lsp')
  if executable(l:fallback)
    return l:fallback
  endif
  return 'lazyverilog-lsp'
endfunction

" ---------------------------------------------------------------------------
" Setup: register the server with yegappan/lsp and enable the client
" ---------------------------------------------------------------------------

" The server reads the files Vim does not show, and must take a GBK one for what
" Vim would.  And it need not send more diagnostics than the client shows: a
" file with 7600 lint messages is 1.3 MB of them after every edit.  It is told
" when it starts.
function! cavim#set_file_encodings() abort
  let s:client_options.fileEncodings = split(&fileencodings, ',')
  let l:options = exists('*LspOptionsGet') ? LspOptionsGet() : {}
  if has_key(l:options, 'maxDiagnostics')
    let s:client_options.maxDiagnostics = l:options.maxDiagnostics
  endif
endfunction

function! cavim#setup() abort
  if exists('g:cavim_setup_done')
    return 1
  endif

  if !exists('*LspAddServer')
    return 0
  endif

  let l:cfg = cavim#config()
  let l:path = cavim#lsp_path()
  if !executable(l:path)
    call cavim#ui#error('lazyverilog-lsp not found: install it or set g:cavim.lsp_path (now ' . l:path . ')')
    return 0
  endif

  let s:client_options = {
        \ 'implicitProject': l:cfg.implicit_project,
        \ 'implicitProjectExclude': l:cfg.implicit_project_exclude,
        \ }
  call cavim#set_file_encodings()
  " Again for a 'fileencodings' set later, before the client's own autocommand
  " (LspEnable() below) starts the server.
  augroup cavim_setup
    autocmd!
    execute 'autocmd FileType' join(l:cfg.filetypes, ',') 'call cavim#set_file_encodings()'
  augroup END
  let l:server = {
        \ 'name': 'lazyverilog',
        \ 'filetype': l:cfg.filetypes,
        \ 'path': l:path,
        \ 'args': l:cfg.lsp_args,
        \ 'initializationOptions': {'lazyverilog': s:client_options},
        \ 'processDiagHandler': function('cavim#lsp#config_diagnostics'),
        \ 'customNotificationHandlers': {
        \   'lazyverilog/renameUnresolved': function('cavim#rename#on_notice'),
        \   'lazyverilog/diagnosticsLeftOut': function('cavim#lsp#on_left_out'),
        \   'window/showMessage': function('cavim#lsp#on_show_message'),
        \ },
        \ 'clientCapabilities': {'workspace': {'inlayHint': {'refreshSupport': v:true}}},
        \ 'customRequestHandlers': {
        \   'workspace/inlayHint/refresh': function('cavim#inlay#on_refresh'),
        \ },
        \ }
  call LspAddServer([l:server])
  command! -nargs=? -bar LspRename call cavim#rename#run(<q-args>)
  " Send the changed lines, not the whole file, for every key (patch lsp/0006).
  call LspOptionsSet({'incrementalSync': v:true})
  " <C-Space> behind `state = ` or `include "dir/ asks too, not only behind a letter.
  call LspOptionsSet({'omniCompleteAllowBare': v:true})
  " <CR> in the completion menu is ours: cavim#complete#attach().
  call LspOptionsSet({'noNewlineInCompletion': v:true})
  let g:LspNotFoundReason = function('cavim#preproc#not_found_reason')

  if !empty(get(l:cfg, 'inlay_hints', 1))
    call LspOptionsSet({'showInlayHints': v:true})
  endif
  call LspOptionsSet(cavim#diag_options(l:cfg))
  call LspOptionsSet({'outlineWinSize': 32, 'outlineKinds': cavim#nav#outline_kinds()})
  " The completion menu: while typing, or with <C-x><C-o> only.
  call LspOptionsSet(empty(l:cfg.auto_complete) ? {'autoComplete': v:false, 'omniComplete': v:true}
        \ : {'autoComplete': v:true})
  " vim-vsnip (bundled extra) expands the server's snippet completions and
  " lists our snippet library in the completion menu.
  if index(['loaded', 'user'], cavim#extras#state('vim-vsnip')) >= 0
    call LspOptionsSet({'snippetSupport': v:true, 'vsnipSupport': v:true})
  endif

  " Enable now so server attachment also works in headless/test runs where
  " VimEnter has not fired yet when the test script starts.
  if exists('*LspEnable')
    try
      call LspEnable()
    catch
    endtry
  endif

  let g:cavim_setup_done = 1
  return 1
endfunction

" yegappan/lsp options for showing diagnostics: by default the message
" after the line, one per line (patch lsp/0002 adds "(+N)" for the others),
" cut at the window edge instead of wrapping.
function! cavim#diag_options(cfg) abort
  if empty(get(a:cfg, 'diag_virtual_text', 1))
    return {'showDiagWithVirtualText': v:false}
  endif
  return {'showDiagWithVirtualText': v:true, 'diagVirtualTextAlign': 'after',
        \ 'diagVirtualTextWrap': 'truncate'}
endfunction

" ---------------------------------------------------------------------------
" Buffer attach (FileType autocmd)
" ---------------------------------------------------------------------------

function! cavim#attach_buffer() abort
  if index(['h', 'vi', 'vinc', 'vlib'], expand('%:e')) >= 0
    call cavim#ftdetect#attach_header()
  endif
  call cavim#fold#setup_window()
  call cavim#fold#attach(bufnr('%'))
  call cavim#complete#attach()
  call cavim#others#attach()
  call cavim#backspace#attach()
  let l:cfg = cavim#config()
  if empty(l:cfg.comment_continue)
    " <CR> after a comment line: the next line is mostly code (a port, a wire).
    setlocal formatoptions-=r formatoptions-=o
  endif
  " J of two comment lines: one "//".
  setlocal formatoptions+=j
  if empty(&l:formatexpr) && empty(&formatprg)
    setlocal formatexpr=cavim#wrap_typed()
  endif
  " CTRL-], CTRL-click, CTRL-W ] and :tag go where gd goes.
  if empty(&l:tagfunc)
    setlocal tagfunc=cavim#nav#tag
  endif
  if !l:cfg.mappings
    return
  endif
  call cavim#nav#maps()
endfunction

" 'formatexpr': 'textwidth' breaks a line while it is typed, but not the
" dashes of a banner off their title.  1: Vim's own formatting.
function! cavim#wrap_typed() abort
  let l:before = strpart(getline('.'), 0, col('.') - 1)
  return !(v:char =~# '^[-=*#/~+]$' && l:before[-4 :] ==# repeat(v:char, 4))
endfunction

" ---------------------------------------------------------------------------
" :CvFormat
" ---------------------------------------------------------------------------

" Format the current buffer, or the given line range.  Returns the number of
" files changed (0 when nothing changed).  LSP line numbers are 0-based;
" :CvFormat's line1/line2 are 1-based and inclusive.
function! cavim#format(mode, line1, line2) abort
  if !&modifiable
    call cavim#ui#error('Format: buffer is not modifiable')
    return 0
  elseif empty(bufname('%'))
    " The server knows a buffer by its file name.
    call cavim#ui#error('Format: save the buffer under a name first')
    return 0
  elseif !cavim#lsp#handles_buffer()
    call cavim#ui#error('Format: this is not an RTL file')
    return 0
  endif
  let l:uri = cavim#lsp#buffer_uri()
  if a:mode ==# 'range'
    let l:args = [l:uri, 'range', a:line1 - 1, a:line2]
  else
    let l:args = [l:uri, 'full', 0, 0]
  endif
  " 'lines': the lines that changed instead of the whole new text.
  let l:res = cavim#lsp#execute('lazyverilog.format', l:args + ['lines'])
  if !l:res.ok
    call cavim#ui#error('Format: ' . l:res.error)
    return 0
  endif
  if type(l:res.result) != v:t_dict || empty(l:res.result)
    call cavim#ui#echo('Format: no changes', 'None')
    return 0
  endif
  if has_key(l:res.result, 'hunks')
    return cavim#lsp#apply_lines(bufnr('%'), l:res.result.hunks, l:res.result.count)
  endif
  return cavim#lsp#apply_workspace_edit(l:res.result, 'format')
endfunction

function! cavim#cmd_format(range, line1, line2) abort
  if a:range > 0
    return cavim#format('range', a:line1, a:line2)
  endif
  return cavim#format('full', 1, line('$'))
endfunction

" ---------------------------------------------------------------------------
" Save / config hooks
" ---------------------------------------------------------------------------

function! cavim#on_will_save() abort
  call cavim#lsp#will_save()
endfunction

function! cavim#config_changed(path) abort
  call cavim#toml#saved(a:path)
  call cavim#profile#changed(a:path)
  call cavim#lsp#config_changed(a:path)
  call cavim#preproc#refresh_all(1)
endfunction

" ---------------------------------------------------------------------------
" Misc commands
" ---------------------------------------------------------------------------

function! cavim#rescan() abort
  call cavim#lsp#refresh_files(1)
  call cavim#index#invalidate()
  let l:res = cavim#ui#with_progress('Rescan: reading the project again...',
        \ {-> cavim#lsp#execute('lazyverilog.rescan', [])})
  if !l:res.ok
    call cavim#ui#error('Rescan: ' . l:res.error)
  else
    call cavim#preproc#refresh_all(1)
    call cavim#ui#echo('Rescan requested', 'None')
  endif
endfunction

function! cavim#info() abort
  let l:srv = cavim#lsp#server()
  let l:lines = []
  call add(l:lines, 'Cavim')
  call add(l:lines, '  lsp binary : ' . cavim#lsp_path())
  call add(l:lines, '  server     : ' . (empty(l:srv) ? 'not attached'
        \ : get(l:srv, 'running', 1) ? 'attached' : 'stopped (:LspServer restart starts it again)'))
  if !empty(l:srv)
    call add(l:lines, '  ready      : ' . get(l:srv, 'ready', 0))
  endif
  let l:toml = cavim#eda#find_toml(expand('%:p'))
  if empty(l:toml)
    call add(l:lines, '  project    : ' . cavim#toml#none())
  else
    let l:d = cavim#eda#read_design(l:toml)
    call add(l:lines, '  project    : ' . fnamemodify(l:toml, ':~') . (empty(l:d.profile) ? '' : ', profile ' . l:d.profile))
    let l:lines += map(cavim#toml#note(l:toml), '"    ! " . v:val')
    let l:res = empty(l:srv) ? {'ok': 0} : cavim#lsp#execute('lazyverilog.projectInfo', [cavim#lsp#buffer_uri(), l:d.profile])
    let l:warning = l:res.ok && type(l:res.result) == v:t_dict ? get(l:res.result, 'warning', '') : ''
    let l:lines += map(split(l:warning, "\n"), '"    ! " . v:val')
    let l:info = l:res.ok && type(l:res.result) == v:t_dict ? l:res.result : {}
    let l:gone = filter(copy(get(l:info, 'filelists', [])), 'get(v:val, "missing")')
    let l:lines += map(l:gone, '"    ! filelist " . v:val.path . " is not there"')
    let l:gone = len(get(l:info, 'missing_files', []))
    if l:gone
      call add(l:lines, printf('    ! %d files of the filelist are not on disk (:cvproject lists them)', l:gone))
    endif
    if has_key(l:info, 'background_compilation')
      call add(l:lines, '  semantic   : ' . (l:info.background_compilation
            \ ? 'after every edit and in :cvlint, :cvlintall (background_compilation = true)'
            \ : 'in :cvlint and :cvlintall only (background_compilation = false)'))
    endif
  endif
  call add(l:lines, '  filetype   : ' . &filetype)
  call add(l:lines, '  buffer uri : ' . (expand('%') ==# '' ? '-' : cavim#lsp#buffer_uri()))
  call add(l:lines, '  extras     : ' . (cavim#extras#enabled() ? join(cavim#extras#status(), ' ') : 'off (extras.enable = 0)'))
  let l:lines += map(cavim#others#report(), {i, line -> (i ? '               ' : '  plugins    : ') . line})
  call add(l:lines, '  lowercase  : ' . cavim#cmdline#status())
  call add(l:lines, '  backspace  : ' . cavim#backspace#status())
  call cavim#ui#preview('Cavim Info', l:lines)
endfunction

function! cavim#complete_align(lead, cmdline, cursorpos) abort
  return filter(['align', 'noalign'], 'v:val =~# "^" . a:lead')
endfunction

function! cavim#complete_eda_tool(arglead, cmdline, pos) abort
  return filter(['VCS', 'SpyGlass', 'Verdi'], 'stridx(tolower(v:val), tolower(a:arglead)) == 0')
endfunction


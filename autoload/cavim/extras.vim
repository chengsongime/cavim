" Extra general-purpose plugins shipped with the offline bundle, and the
" built-in Vim packages we turn on.  The third-party plugins are pinned in
" scripts/extras/pins.sh and live in pack/cavim/opt/ (bundle) or
" build/extras/pack/cavim/opt/ (development, scripts/fetch-extras.sh).
"
" This file is the only place they are configured: load order, settings that
" must exist before a plugin loads, mappings, and Verilog-specific additions.
" Options (g:cavim.extras):
"   enable    0 skips everything below
"   disable   names to skip, e.g. ['vim-signify', 'fzf.vim', 'comment']
"   mappings  0 keeps the plugins but installs no mappings: neither ours nor
"             the plugins' own defaults (gc, ys, ]c, %, ...)
" A plugin that is already loaded (the user's own copy) is left alone, and a
" key the user mapped before keeps the user's mapping (REVIEW EX-02).
" A plugin whose library is not loaded is skipped with the reason (EX-03).

if exists('g:autoloaded_cavim_extras')
  finish
endif
let g:autoloaded_cavim_extras = 1

" name -> 'loaded' | 'user' | 'disabled' | 'missing' | 'error: ...'
let s:status = {}
let s:root = fnamemodify(resolve(expand('<sfile>:p')), ':h:h:h')

" Load order matters: libraries before their users.
" [name, kind, test-for-already-loaded]
let s:plugins = [
      \ ['matchit',          'builtin', 'exists("g:loaded_matchit")'],
      \ ['comment',          'builtin', '!empty(maparg("<Plug>(comment-toggle)", "n"))'],
      \ ['cfilter',          'builtin', 'exists(":Cfilter") == 2'],
      \ ['editorconfig',     'builtin', 'exists("g:loaded_EditorConfig")'],
      \ ['vim-ingo-library', 'extra',   '!empty(globpath(&rtp, "autoload/ingo/msg.vim"))'],
      \ ['vim-mark',         'extra',   'exists("g:loaded_mark")'],
      \ ['vim-repeat',       'extra',   '!empty(globpath(&rtp, "autoload/repeat.vim"))'],
      \ ['vim-vsnip',        'extra',   'exists("g:loaded_vsnip")'],
      \ ['vim-surround',     'extra',   'exists("g:loaded_surround")'],
      \ ['vim-easy-align',   'extra',   'exists("g:loaded_easy_align_plugin")'],
      \ ['vim-signify',      'extra',   'exists("g:loaded_signify") || exists("g:loaded_gitgutter")'],
      \ ['fzf',              'extra',   'exists("g:loaded_fzf")'],
      \ ['fzf.vim',          'extra',   'exists("g:loaded_fzf_vim")'],
      \ ]

" name -> library it needs (loaded first, see the order above)
let s:needs = {'vim-mark': 'vim-ingo-library', 'fzf.vim': 'fzf'}

function! cavim#extras#names() abort
  return map(copy(s:plugins), 'v:val[0]')
endfunction

" ['name:state', ...] in load order (for :CvInfo and cavim-doctor); empty when
" extras.enable is 0 (see cavim#extras#enabled()).
function! cavim#extras#status() abort
  return map(filter(cavim#extras#names(), 'has_key(s:status, v:val)'),
        \ 'v:val . ":" . s:status[v:val]')
endfunction

function! cavim#extras#enabled() abort
  return cavim#config().extras.enable ? 1 : 0
endfunction

function! cavim#extras#state(name) abort
  return get(s:status, a:name, '')
endfunction

" Called once from plugin/cavim.vim, i.e. after the user's vimrc.
function! cavim#extras#load() abort
  let l:cfg = cavim#config().extras
  if !l:cfg.enable
    return
  endif
  let l:maps = maplist()
  for [l:name, l:kind, l:have] in s:plugins
    if index(l:cfg.disable, l:name) >= 0
      let s:status[l:name] = 'disabled'
      continue
    endif
    if eval(l:have)
      let s:status[l:name] = 'user'
      continue
    endif
    let l:lib = get(s:needs, l:name, '')
    if l:lib !=# '' && index(['loaded', 'user'], get(s:status, l:lib, '')) < 0
      let s:status[l:name] = 'skipped (needs ' . l:lib . ')'
      continue
    endif
    let l:env = {}
    for l:var in ['FZF_DEFAULT_COMMAND', 'FZF_DEFAULT_OPTS', 'RIPGREP_CONFIG_PATH']
      let l:env[l:var] = getenv(l:var)
    endfor
    let l:hook = 's:pre_' . substitute(l:name, '\W', '_', 'g')
    if exists('*' . l:hook)
      call call(l:hook, [l:cfg])
    endif
    try
      execute 'packadd' l:name
      let s:status[l:name] = eval(l:have) ? 'loaded' : 'error: not active after packadd'
    catch /^Vim\%((\a\+)\)\=:E919:/
      let s:status[l:name] = 'missing'
    catch
      let s:status[l:name] = 'error: ' . v:exception
    endtry
    let l:maps = s:settle_maps(l:maps, l:cfg.mappings)
    if s:status[l:name] !=# 'loaded'
      " Settings made for a plugin that did not load are taken back.
      for [l:var, l:val] in items(l:env)
        call setenv(l:var, l:val)
      endfor
    endif
  endfor
  for l:name in keys(s:status)
    let l:hook = 's:post_' . substitute(l:name, '\W', '_', 'g')
    if s:status[l:name] ==# 'loaded' && exists('*' . l:hook)
      call call(l:hook, [l:cfg])
    endif
  endfor
endfunction

" Global mappings of a maplist() by mode letter: {'n|lhs': maparg dict}; modes
" ' ', 'v', '!' are split into the single modes they cover.
function! s:by_mode(maps) abort
  let l:out = {}
  for l:m in a:maps
    if !l:m.buffer
      for l:c in split(substitute(substitute(substitute(l:m.mode, ' ', 'nxso', ''),
            \ 'v', 'xs', ''), '!', 'ic', ''), '\zs')
        let l:out[l:c . '|' . l:m.lhs] = l:m
      endfor
    endif
  endfor
  return l:out
endfunction

" After a packadd: a key the plugin mapped over the user's mapping gets the
" user's back; a key it newly mapped is removed unless keep_new.  <Plug>
" mappings are the plugin's interface and stay.  before: maplist() before the
" packadd; returns it as it is now.
function! s:settle_maps(before, keep_new) abort
  let l:after = maplist()
  if l:after ==# a:before
    return l:after
  endif
  " Only what the plugin changed: looking at every mapping again after each
  " plugin took 200 ms of every start.
  let l:old = {}
  for l:m in a:before
    let l:old[l:m.mode . '|' . l:m.lhs . '|' . l:m.buffer] = l:m
  endfor
  let l:new = filter(copy(l:after), {_, m -> m.lhs !~? '^<Plug>'
        \ && get(l:old, m.mode . '|' . m.lhs . '|' . m.buffer, {}) != m})
  if empty(l:new)
    return l:after
  endif
  let l:was = s:by_mode(a:before)
  for [l:key, l:m] in items(s:by_mode(l:new))
    let [l:c, l:lhs] = [l:key[0], l:key[2:]]
    if has_key(l:was, l:key)
      execute 'silent!' l:c . 'unmap' l:lhs
      call mapset(l:c, 0, l:was[l:key])
    elseif !a:keep_new
      execute 'silent!' l:c . 'unmap' l:lhs
    endif
  endfor
  return maplist()
endfunction

" Map lhs to rhs (recursive only for <Plug> targets) unless the user already
" mapped that lhs, or that <Plug> target, in that mode.
function! s:map(modes, lhs, rhs) abort
  for l:m in split(a:modes, '\zs')
    if empty(maparg(a:lhs, l:m)) && !(a:rhs =~# '^<Plug>' && hasmapto(a:rhs, l:m))
      execute l:m . (a:rhs =~# '^<Plug>' ? 'map' : 'noremap') a:lhs a:rhs
    endif
  endfor
endfunction


" ---------------------------------------------------------------------------
" vim-mark: our own key layout instead of its defaults.  The defaults use
" <unique> (E227 at startup when the user already maps <Leader>n or *) and
" <Leader>r / <Leader>gm, which make <Leader>rn/rt/rw and <Leader>g wait for
" 'timeoutlen'.  MarkRegex moves to <Leader>R; MarkPartialWord is unmapped.
" ---------------------------------------------------------------------------
function! s:pre_vim_mark(cfg) abort
  let g:mw_no_mappings = 1
  " Verilog names are case-sensitive, whatever 'ignorecase' is for searching.
  let g:mwIgnoreCase = get(g:, 'mwIgnoreCase', 0)
endfunction

function! s:post_vim_mark(cfg) abort
  if !a:cfg.mappings
    return
  endif
  call s:map('nx', '<Leader>m', '<Plug>MarkSet')
  call s:map('nx', '<Leader>R', '<Plug>MarkRegex')
  call s:map('n', '<Leader>n', '<Plug>MarkClear')
  call s:map('n', '<Leader>*', '<Plug>MarkSearchCurrentNext')
  call s:map('n', '<Leader>#', '<Plug>MarkSearchCurrentPrev')
  call s:map('n', '<Leader>/', '<Plug>MarkSearchAnyNext')
  call s:map('n', '<Leader>?', '<Plug>MarkSearchAnyPrev')
  call s:map('n', '*', '<Plug>MarkSearchNext')
  call s:map('n', '#', '<Plug>MarkSearchPrev')
endfunction

" ---------------------------------------------------------------------------
" vim-vsnip: one snippet engine for
"   - the server's snippet completions (module, always_ff, case, for, ...):
"     yegappan/lsp inserts only their label, we expand the body on CompleteDone;
"   - our RTL library, snippets/{verilog,systemverilog}.json, with short
"     prefixes that do not repeat the server's (ffar, fsm, sync2, uvmdrv, ...);
"     ~/.vsnip/<filetype>.json (the user's own) is searched first;
"   - new-file templates, templates/newfile.<ext> (extras.new_file_template).
" Keys (insert/select): <C-j> expand or jump, <Tab>/<S-Tab> next/previous field;
" <Tab> also expands a snippet's name that stands alone on its line.
" ---------------------------------------------------------------------------
function! s:pre_vim_vsnip(cfg) abort
  let g:vsnip_snippet_dirs = get(g:, 'vsnip_snippet_dirs', []) + [s:root . '/snippets']
endfunction

function! s:post_vim_vsnip(cfg) abort
  call vsnip#variable#register('CV_AUTHOR', function('s:var_author'))
  call vsnip#variable#register('CV_GUARD', function('s:var_guard'))
  call vsnip#variable#register('CV_MODULE', {c -> cavim#extras#file_names(expand('%:p')).module})
  call vsnip#variable#register('CV_TB', {c -> cavim#extras#file_names(expand('%:p')).tb})
  call vsnip#variable#register('CV_DUT', {c -> cavim#extras#file_names(expand('%:p')).dut})
  call vsnip#variable#register('CV_DATE', {c -> cavim#extras#today()})
  call vsnip#variable#register('CV_AUTHOR_COL', {c -> s:author_col()})
  call vsnip#variable#register('CV_CUR_MODULE', {c -> cavim#extras#current_module()})
  call vsnip#variable#register('CV_CLK', {c -> cavim#extras#clock()[0]})
  call vsnip#variable#register('CV_RST', {c -> cavim#extras#clock()[1]})
  call vsnip#variable#register('CV_REV_NEXT', {c -> s:rev_col(cavim#extras#next_revision())})
  if a:cfg.mappings
    for l:m in ['i', 's']
      if empty(maparg('<C-j>', l:m))
        " Insert mode first adds the DLY parameter a snippet's <= #DLY needs,
        " outside the snippet session (vsnip diffs the whole buffer).  <C-g>u: u
        " takes the snippet back, not the lines typed before it too.
        execute l:m . 'map <expr> <C-j> cavim#extras#available() ? '
              \ . (l:m ==# 'i' ? '(vsnip#expandable() ? "<C-g>u" : "") . "<Cmd>call cavim#extras#before_expand()<CR>' : '"')
              \ . '<Plug>(vsnip-expand-or-jump)" : "<C-j>"'
      endif
      if empty(maparg('<Tab>', l:m))
        execute l:m . 'map <expr> <Tab> cavim#extras#jumpable(1) ? "<Plug>(vsnip-jump-next)" : '
              \ . 'cavim#inst#jumpable(1) ? "<Cmd>call cavim#inst#jump(1)<CR>" : '
              \ . (l:m ==# 'i' ? 'cavim#extras#tab_expands() ? "<C-j>" : ' : '') . '"<Tab>"'
      endif
      if empty(maparg('<S-Tab>', l:m))
        execute l:m . 'map <expr> <S-Tab> cavim#extras#jumpable(-1) ? "<Plug>(vsnip-jump-prev)" : '
              \ . 'cavim#inst#jumpable(-1) ? "<Cmd>call cavim#inst#jump(-1)<CR>" : "<S-Tab>"'
      endif
    endfor
  endif
  augroup cavim_extras_vsnip
    autocmd!
    autocmd FileType verilog,systemverilog
          \ autocmd! cavim_extras_vsnip CompleteDone <buffer> call cavim#extras#complete_done()
    autocmd FileType verilog,systemverilog
          \ autocmd! cavim_extras_vsnip InsertLeave <buffer> call cavim#extras#banner_insert_leave()
    autocmd BufNewFile *.sv,*.svh,*.v,*.vh call cavim#extras#new_file()
    autocmd User vsnip#expand call s:delay_back()
    autocmd User vsnip#jump call s:last_field()
  augroup END
endfunction

" vim-vsnip has one session for all buffers.  The one of a template left in
" another buffer would take a new snippet in, and keep its fields from <Tab>.
function! s:own_session() abort
  let l:session = vsnip#get_session()
  if !empty(l:session) && l:session.bufnr != bufnr('%')
    call vsnip#deactivate()
  endif
endfunction

function! cavim#extras#available() abort
  call s:own_session()
  return vsnip#available(1)
endfunction

function! cavim#extras#jumpable(direction) abort
  call s:own_session()
  return vsnip#jumpable(a:direction)
endfunction

" <Tab> after the name of a snippet that is all of its line: `ffar<Tab>`.
function! cavim#extras#tab_expands() abort
  let l:word = matchstr(strpart(getline('.'), 0, col('.') - 1), '^\s*\zs\h\w*$')
  if empty(l:word) || strpart(getline('.'), col('.') - 1) =~# '^\k'
    return 0
  endif
  let l:ctx = vsnip#get_context()
  return !empty(l:ctx) && index(l:ctx.snippet.prefix, l:word) >= 0
endfunction

" Rule 4: a library snippet writes register updates as `<= #DLY`.  When the
" module has no DLY yet (a macro of that name does not count: #DLY is not
" `DLY), add `parameter DLY = 0.1;` as AutoFF does (below a `// Local
" parameters` heading of the module when there is one, else right after the
" module header), so the expansion compiles and the rule is kept.  With
" register_delay = false in the project's lazyverilog.toml: a plain `<=`.
let s:undelayed = []
function! cavim#extras#before_expand() abort
  call s:delay_back()
  let l:ctx = vsnip#get_context()
  if empty(l:ctx) || join(get(l:ctx.snippet, 'body', []), "\n") !~# '#DLY\>'
    return
  endif
  if get(cavim#eda#table(cavim#eda#find_toml(expand('%:p')), 'lint.statement'), 'register_delay', 1) is 0
    " (vsnip expands its own copy of the snippet: changed until it has.)
    let s:undelayed = [l:ctx.snippet, l:ctx.snippet.body]
    let l:ctx.snippet.body = map(copy(l:ctx.snippet.body), 'substitute(v:val, "#DLY\\s*", "", "g")')
    return
  endif
  call cavim#extras#ensure_dly(line('.'), matchstr(getline('.'), '^\s*'))
endfunction

function! s:delay_back() abort
  if !empty(s:undelayed)
    let s:undelayed[0].body = s:undelayed[1]
    let s:undelayed = []
  endif
endfunction

" The code of lines: without comments, strings and `define texts, and the
" lines that end inside one of them ({index: 1}: nothing goes in after those).
" match() finds the lines to look at: a netlist has 20,000 others.
function! s:code_only(lines) abort
  let l:code = copy(a:lines)
  let l:open = {}
  let l:i = 0
  while 1
    let l:i = match(l:code, '\C"\|/[/*]\|^\s*`define\>', l:i)
    if l:i < 0
      return [l:code, l:open]
    endif
    let l:text = substitute(l:code[l:i], '"\%(\\.\|[^"\\]\)*"\|//.*$\|/\*.\{-}\*/', ' ', 'g')
    let l:code[l:i] = l:text
    let l:to = l:i
    if l:text =~# '^\s*`define\>'
      let l:to = match(a:lines, '\\\@1<!$', l:i)
      let l:rest = ''
      let l:code[l:i] = ''
    elseif l:text =~# '/\*'
      let l:code[l:i] = matchstr(l:text, '^.\{-}\ze/\*')
      let l:to = match(a:lines, '\*/', l:i + 1)
      let l:rest = l:to < 0 ? '' : ' ' . strpart(a:lines[l:to], matchend(a:lines[l:to], '\*/'))
    endif
    let l:to = l:to < 0 ? len(a:lines) : l:to
    for l:j in range(l:i, l:to - 1)
      let l:open[l:j] = 1
      if l:j + 1 < len(l:code)
        let l:code[l:j + 1] = l:j + 1 == l:to ? l:rest : ''
      endif
    endfor
    " (The end of a comment is looked at again: more may start after it.)
    let l:i = l:to > l:i ? l:to : l:i + 1
  endwhile
endfunction

" Index of the line with the `;` that ends the module header starting at line
" from, or -1.  The one of an `import p::*;` in the header does not count.
function! s:header_end(code, from) abort
  let l:depth = 0
  let l:import = 0
  for l:i in range(a:from, len(a:code) - 1)
    let l:pos = 0
    while 1
      let [l:tok, l:start, l:pos] = matchstrpos(a:code[l:i], '\C[();]\|\<import\>', l:pos)
      if l:start < 0
        break
      elseif l:tok ==# ';' && l:depth == 0
        if !l:import
          return l:i
        endif
        let l:import = 0
      elseif l:tok ==# 'import'
        let l:import = 1
      elseif l:tok !=# ';'
        let l:depth += l:tok ==# '(' ? 1 : -1
      endif
    endwhile
  endfor
  return -1
endfunction

let s:timeunit = '\C^\s*time\%(unit\|precision\)\>.*;'
let s:module = '\C^\s*\%((\*.\{-}\*)\s*\)\=\%(macro\)\=module\>'
" Adds the DLY parameter to the module around line lnum, indented by indent.
" Returns the line it was added after, or 0 when nothing was added.
function! cavim#extras#ensure_dly(lnum, indent) abort
  let l:lines = getline(1, '$')
  let [l:code, l:open] = s:code_only(l:lines)
  let l:cur = a:lnum - 1
  let l:start = -1
  let l:i = match(l:code, s:module)
  while l:i >= 0 && l:i <= l:cur
    let l:start = l:i
    let l:i = match(l:code, s:module, l:i + 1)
  endwhile
  let l:end = l:start < 0 ? -1 : match(l:code, '\C^\s*endmodule\>', l:start)
  if l:start < 0 || l:end >= 0 && l:end < l:cur
    return 0
  endif
  " Declared: `DLY =`, also on a line of its own in a parameter list.  (A
  " `define DLY is another thing: #DLY does not see it.)
  let l:text = join(l:code[l:start : l:end], "\n")
  if stridx(l:text, 'DLY') >= 0 && l:text =~# '\.\@1<!\<DLY\>\_s*\%(\[[^]]*\]\_s*\)*==\@!'
    return 0
  endif
  let l:at = s:header_end(l:code, l:start)
  while l:at >= 0 && has_key(l:open, l:at)
    let l:at += 1
  endwhile
  " Nothing may stand in front of a timeunit or timeprecision of the module.
  let l:i = l:at < 0 ? -1 : match(l:code, s:timeunit, l:at + 1)
  while l:i >= 0 && l:i < l:cur
    let l:at = l:i
    let l:i = match(l:code, s:timeunit, l:i + 1)
  endwhile
  " Not in an `ifdef branch that ends before the cursor.
  let l:conds = 0
  let l:i = l:at < 0 ? -1 : match(l:code, s:cond, l:at + 1)
  while l:i >= 0 && l:i < l:cur
    let l:conds += l:code[l:i] =~# '`if' ? 1 : -1
    if l:conds < 0
      let [l:at, l:conds] = [l:i, 0]
    endif
    let l:i = match(l:code, s:cond, l:i + 1)
  endwhile
  if l:at < 0 || l:at >= l:cur
    return 0
  endif
  " Below a heading for local parameters, if that is at module level.
  let l:i = match(l:lines, '\c^\s*//.*local param', l:at + 1)
  while l:i >= 0 && l:i < l:cur
    if s:module_level(l:code[l:at + 1 : l:i]) && !has_key(l:open, l:i - 1)
      let l:at = l:i + (l:i + 1 < l:cur && l:lines[l:i + 1] =~# '^\s*// -' ? 1 : 0)
      break
    endif
    let l:i = match(l:lines, '\c^\s*//.*local param', l:i + 1)
  endwhile
  call append(l:at + 1, a:indent . 'parameter DLY = 0.1;')
  return l:at + 1
endfunction

" Whether the end of code (the lines after the header) is between two items of
" the module: nothing open, no `ifdef.  In doubt not.
let s:cond = '\C^\s*`\%(ifdef\|ifndef\|endif\)\>'
let s:opens = '\C\<\%(begin\|function\|task\|generate\|case[xz]\=\|randcase\|fork\|class\|covergroup\|property\|sequence\|clocking\|specify\|checker\|table\)\>\|[([{]\|`ifn\=def\>'
let s:closes = '\C\<\%(end\%(function\|task\|generate\|case\|class\|group\|property\|sequence\|clocking\|specify\|checker\|table\)\=\|join\%(_any\|_none\)\=\)\>\|[)\]}]\|`endif\>'

function! s:module_level(code) abort
  let l:code = filter(copy(a:code), 'v:val =~# "\\S"')
  let l:level = 0
  for l:line in l:code
    let l:level += count(substitute(l:line, s:opens, "\x01", 'g'), "\x01")
          \ - count(substitute(l:line, s:closes, "\x01", 'g'), "\x01")
  endfor
  call filter(l:code, 'v:val !~# "^\\s*`"')
  return l:level == 0 && (empty(l:code)
        \ || l:code[-1] =~# '\%(;\|\<\%(end\w*\|join\w*\)\%(\s*:\s*\w\+\)\=\)\s*$')
endfunction

function! s:var_author(context) abort
  let l:a = cavim#config().extras.author
  return empty(l:a) ? $USER : l:a
endfunction

" The author in the 12-column field of the revision table.
function! s:author_col() abort
  let l:a = s:var_author({})
  return l:a . repeat(' ', max([2, 12 - strdisplaywidth(l:a)]))
endfunction

" Today as YYYY-MM-DD (test hook: test_date).
function! cavim#extras#today() abort
  let l:t = get(cavim#config(), 'test_date', '')
  return empty(l:t) ? strftime('%Y-%m-%d') : l:t
endfunction

" Names from a file name: the module in upper case, and for a testbench TB_<name>
" testing <NAME> (a tb_ prefix or _tb suffix dropped); as the file name has them when
" the naming rules of the project's lazyverilog.toml ask for that (cavim#toml#name).
" What an identifier cannot have becomes _ (my-fifo.sv: MY_FIFO), and a digit in
" front gets an M_ (2port.sv: M_2PORT).
function! cavim#extras#file_names(fname) abort
  let l:base = substitute(fnamemodify(a:fname, ':t:r'), '[^A-Za-z0-9_]', '_', 'g')
  let l:dut = substitute(l:base, '\c^tb_\|_tb$', '', '')
  let l:dut = empty(l:dut) ? l:base : l:dut
  let l:key = l:base =~? '_\%(if\|intf\)$' ? 'interface_pattern' : 'module_pattern'
  let [l:base, l:dut] = map([l:base, l:dut], '(v:val =~# "^\\d" ? "M_" : "") . v:val')
  let l:names = {}
  for [l:what, l:house, l:name] in [['module', toupper(l:base), l:base], ['dut', toupper(l:dut), l:dut],
        \ ['tb', 'TB_' . toupper(l:dut), l:base]]
    " (A name without a directory is of no project.)
    let l:names[l:what] = stridx(a:fname, '/') < 0 ? l:house
          \ : cavim#toml#name(a:fname, l:key, [l:house, l:name, tolower(l:name)])
  endfor
  return l:names
endfunction

" The module, interface or program around the cursor (the file's module
" name when there is none above it), for the fsdb snippet.
function! cavim#extras#current_module() abort
  let l:pat = '\C^\s*\%(module\|macromodule\|interface\|program\)\s\+\%(\%(automatic\|static\)\s\+\)\=\(\h\w*\)'
  for l:lnum in range(line('.'), 1, -1)
    let l:line = getline(l:lnum)
    if l:lnum < line('.') && l:line =~# '^\s*end\%(module\|interface\|program\)\>'
      break
    endif
    let l:m = matchlist(l:line, l:pat)
    if !empty(l:m)
      return l:m[1]
    endif
  endfor
  return cavim#extras#file_names(expand('%:p')).module
endfunction

" [clock, reset (active low)] for a clocked block at the cursor: those of the
" block above it, else the first ones of the module's inputs.  One without a
" match is clk, rst_n.  (The menu asks once for each snippet: kept.)
let s:clock = {'at': [], 'names': []}
function! cavim#extras#clock() abort
  let l:at = [bufnr('%'), b:changedtick, line('.')]
  if s:clock.at != l:at
    let s:clock = {'at': l:at, 'names': s:clock_names()}
  endif
  return s:clock.names
endfunction

function! s:clock_names() abort
  let [l:clk, l:rst] = ['', '']
  let l:inputs = []
  for l:lnum in range(line('.') - 1, max([1, line('.') - 5000]), -1)
    let l:line = substitute(getline(l:lnum), '//.*$', '', '')
    let l:m = matchlist(l:line, '\C^\s*always\w*\s*@\s*(\s*posedge\s\+\(\h\w*\)\%(\s*\%(\<or\>\|,\)\s*negedge\s\+\(\h\w*\)\)\=')
    if !empty(l:m) && empty(l:clk)
      let [l:clk, l:rst] = l:m[1:2]
      if !empty(l:rst)
        break
      endif
    endif
    if l:line =~# '\C^\s*input\>'
      call extend(l:inputs, reverse(split(substitute(l:line, '\[[^]]*\]', ' ', 'g'), '\W\+')[1:]))
    endif
    if l:line =~# '\C^\s*\%(module\|macromodule\|interface\|program\|end\%(module\|interface\|program\)\)\>'
      break
    endif
  endfor
  call reverse(l:inputs)
  if empty(l:clk)
    let l:clk = get(filter(copy(l:inputs), 'v:val =~? "\\%(^\\|_\\)[ahps]\\=\\%(clk\\|clock\\)\\%(_\\|\\d*$\\)"'
          \ . ' && !cavim#protocol#clock_control(v:val)'), 0, 'clk')
  endif
  if empty(l:rst)
    " Active low: the n is a mark of its own (rst_n, aresetn), not the end of rst_in.
    let l:rst = get(filter(copy(l:inputs), 'v:val =~? "\\%(rst\\|reset\\)\\%(\\%(_\\w\\+\\)\\=_[as]\\=\\)\\=n\\%(_\\=i\\|_in\\)\\=$"'), 0, 'rst_n')
  endif
  return [l:clk, l:rst]
endfunction

" The version after the highest row of the file's revision table
" ("//   1.0      2026-12-19  ..."): +0.1, so 1.9 is followed by 2.0.
function! cavim#extras#next_revision() abort
  let l:best = []
  for l:line in getline(1, '$')
    let l:m = matchlist(l:line, '^//\s\+\(\d\+\)\.\(\d\+\)\s\+\d\{4}-\d\d-\d\d\>')
    if !empty(l:m) && (empty(l:best) || str2nr(l:m[1]) > l:best[0]
          \ || (str2nr(l:m[1]) == l:best[0] && str2nr(l:m[2]) > l:best[1]))
      let l:best = [str2nr(l:m[1]), str2nr(l:m[2])]
    endif
  endfor
  if empty(l:best)
    return '1.0'
  endif
  return l:best[1] >= 9 ? (l:best[0] + 1) . '.0' : l:best[0] . '.' . (l:best[1] + 1)
endfunction

" A version in the 9-column field of the revision table.
function! s:rev_col(v) abort
  return a:v . repeat(' ', max([2, 9 - strdisplaywidth(a:v)]))
endfunction

" InsertLeave: re-pad the banner on this line.  A snippet session may be
" active (a template or sec2 being filled: <Tab> passes through select mode
" and so through InsertLeave).  vsnip ends the session on an edit outside
" the current field, and the next <Tab> would then type a tab, so the edit
" is made with vsnip following it: its pending changes first, then ours with
" edits anywhere in the snippet accepted, so its model has the new dashes.
function! cavim#extras#banner_insert_leave() abort
  " Once per line of ":g/x/normal A...": most lines are no banner.
  if stridx(getline('.'), '// ---- ') < 0
    return
  endif
  let l:session = exists('*vsnip#get_session') ? vsnip#get_session() : {}
  if empty(l:session)
    call cavim#extras#repad_banner(line('.'))
    return
  endif
  call l:session.flush_changes()
  let l:saved = g:vsnip_deactivate_on
  let g:vsnip_deactivate_on = g:vsnip#DeactivateOn.OutsideOfSnippet
  try
    if cavim#extras#repad_banner(line('.'))
      call l:session.flush_changes()
    endif
  finally
    let g:vsnip_deactivate_on = l:saved
  endtry
endfunction

" Leaving insert mode on a "// ---- Title ---" banner: dashes so the line
" is extras.banner_width columns (at least four after the title).
function! cavim#extras#repad_banner(lnum) abort
  let l:m = matchlist(getline(a:lnum), '^\(\s*// ---- .\{-}\S\) -\{4,}\s*$')
  if empty(l:m)
    return 0
  endif
  let l:width = get(cavim#config().extras, 'banner_width', 80)
  if l:width <= 0
    return 0
  endif
  let l:new = l:m[1] . ' ' . repeat('-', max([4, l:width - strdisplaywidth(l:m[1] . ' ')]))
  if l:new ==# getline(a:lnum)
    return 0
  endif
  call setline(a:lnum, l:new)
  return 1
endfunction

function! s:var_guard(context) abort
  return toupper(substitute(expand('%:t'), '\W', '_', 'g'))
endfunction

" The text of an LSP snippet item, or '' when it is plain text.
function! cavim#extras#snippet_body(item) abort
  if type(a:item) != v:t_dict || get(a:item, 'insertTextFormat', 1) != 2
    return ''
  endif
  if type(get(a:item, 'textEdit', 0)) == v:t_dict
    let l:body = get(a:item.textEdit, 'newText', '')
  else
    let l:body = get(a:item, 'insertText', get(a:item, 'label', ''))
  endif
  " Nothing to expand: no tab stops, placeholders, escapes or lines.
  return l:body =~# '[$\\\n]' ? l:body : ''
endfunction

" CompleteDone in Verilog buffers: replace the label yegappan/lsp inserted
" for a server snippet with the expanded snippet.
function! cavim#extras#complete_done() abort
  call cavim#extras#expand_completed(get(v:completed_item, 'user_data', ''),
        \ get(v:completed_item, 'word', ''))
endfunction

" Expand the snippet of LSP item a:item whose label a:word was just inserted
" before the cursor.  Text may not change inside CompleteDone, so this runs
" from a timer; by then the user may have left the window or edited the
" text, and the expansion must not land anywhere else (EX-01).
function! cavim#extras#expand_completed(item, word) abort
  let l:body = cavim#extras#snippet_body(a:item)
  if empty(l:body) || empty(a:word)
    return
  endif
  let l:lnum = line('.')
  let l:col = col('.') - len(a:word)
  if l:col < 1 || strpart(getline(l:lnum), l:col - 1, len(a:word)) !=# a:word
    return
  endif
  let l:ctx = {'win': win_getid(), 'buf': bufnr('%'), 'tick': b:changedtick,
        \ 'lnum': l:lnum, 'col': l:col, 'word': a:word, 'body': l:body}
  call timer_start(0, {-> s:expand_at(l:ctx)})
endfunction

function! s:expand_at(ctx) abort
  if win_getid() != a:ctx.win || bufnr('%') != a:ctx.buf
        \ || b:changedtick != a:ctx.tick
        \ || strpart(getline(a:ctx.lnum), a:ctx.col - 1, len(a:ctx.word)) !=# a:ctx.word
    return
  endif
  let l:line = getline(a:ctx.lnum)
  call setline(a:ctx.lnum, strpart(l:line, 0, a:ctx.col - 1) . strpart(l:line, a:ctx.col - 1 + len(a:ctx.word)))
  call cursor(a:ctx.lnum, a:ctx.col)
  call s:own_session()
  call vsnip#anonymous(a:ctx.body)
endfunction

" BufNewFile *.sv/*.svh/*.v/*.vh: expand the RTL module template (or the
" header template) into the empty buffer; :CvNew picks another kind.
" Templates: templates/<kind>.<ext>, the RTL module and headers being
" newfile.<ext>; extras.new_file_template = '<dir>' uses that directory.
let s:kinds = {'sv': ['rtl', 'top', 'tb', 'pkg', 'if'], 'v': ['rtl', 'top', 'tb'], 'svh': ['header'], 'vh': ['header']}
let s:pending_kind = ''
let s:dut = ''

" :CvNew asks for a template also when new_file_template is 0: the bundled one.
function! cavim#extras#template_file(kind, ext) abort
  let l:t = cavim#config().extras.new_file_template
  let l:dir = type(l:t) == v:t_string ? expand(l:t) : s:root . '/templates'
  let l:name = a:kind ==# 'rtl' || a:kind ==# 'header' ? 'newfile' : a:kind
  return l:dir . '/' . l:name . '.' . a:ext
endfunction

" The template a new file's name asks for: x_pkg, x_if, tb_x, x_tb.
function! s:kind_of(name, ext) abort
  let l:kinds = get(s:kinds, a:ext, ['rtl'])
  for [l:pat, l:kind] in [['\c_\%(pkg\|package\)$', 'pkg'], ['\c_\%(if\|intf\)$', 'if'], ['\c^tb_\|_tb$', 'tb']]
    if a:name =~# l:pat && index(l:kinds, l:kind) >= 0
      return l:kind
    endif
  endfor
  return l:kinds[0]
endfunction

function! cavim#extras#new_file() abort
  let l:kind = s:pending_kind
  let s:pending_kind = ''
  if empty(l:kind) && empty(cavim#config().extras.new_file_template) || line('$') > 1 || !empty(getline(1))
    return
  endif
  let l:ext = expand('%:e')
  if empty(l:kind)
    let l:kind = s:kind_of(expand('%:t:r'), l:ext)
  endif
  let l:file = cavim#extras#template_file(l:kind, l:ext)
  if filereadable(l:file)
    let l:lines = readfile(l:file)
    if l:kind ==# 'tb'
      let l:lines = cavim#tb#fill(l:lines, empty(s:dut) ? s:dut_of(expand('%:p')) : s:dut)
    endif
    if type(cavim#config().extras.new_file_template) != v:t_string
      let l:lines = cavim#toml#fit(l:lines, l:kind, expand('%:p'))
      let b:cavim_fitted = cavim#toml#indent_size(expand('%:p')) > 0
    endif
    call s:own_session()
    call vsnip#anonymous(join(l:lines, "\n"))
    call timer_start(0, function('s:field_hint', [bufnr('%')]))
  endif
endfunction

" Vim is in Select mode now, where a : command goes into the file: said until the next
" key.  In a popup, as `-- SELECT --` is drawn over every message.
function! s:field_hint(bnr, timer) abort
  if bufnr('%') != a:bnr || mode() !=# 's'
    return
  endif
  let l:text = 'New file from a template: type over the field, <Tab> next field, <Esc> before a : command'
        \ . ' (never: extras.new_file_template = 0)'
  silent echomsg '[Cavim]' l:text
  call popup_create(l:text, {'line': &lines - &cmdheight - 1, 'col': 1, 'pos': 'botleft', 'maxheight': 2,
        \ 'padding': [0, 1, 0, 1], 'highlight': 'Pmenu', 'moved': 'any', 'filter': function('s:hint_key')})
endfunction

" Any key takes the hint away, also one that leaves the cursor where it is (<Esc>, a :
" command), and does what it does.
function! s:hint_key(id, key) abort
  if index(["\<CursorHold>", "\<Ignore>", "\<MouseMove>", "\<FocusGained>", "\<FocusLost>"], a:key) < 0
    call popup_close(a:id)
  endif
  return 0
endfunction

" The last field of a new file is an empty line: indented as `o` would, when the
" project says how; blanks alone do not stay.
function! s:last_field() abort
  if !get(b:, 'cavim_fitted', 0) || vsnip#jumpable(1) || !empty(getline('.'))
    return
  endif
  let b:cavim_fitted = 0
  if mode()[0] ==# 'i'
    call s:indent_empty()
  else
    autocmd cavim_extras_vsnip InsertEnter <buffer> ++once call s:indent_empty()
  endif
endfunction

function! s:indent_empty() abort
  if !empty(getline('.')) || empty(&indentexpr)
    return
  endif
  let v:lnum = line('.')
  " (In front of what is typed ahead.)
  call feedkeys(repeat(' ', max([0, eval(&indentexpr)])), 'ni')
  autocmd cavim_extras_vsnip InsertLeave <buffer> ++once if getline('.') =~# '^\s\+$' | call setline('.', '') | endif
endfunction

" The module a testbench's file name means, as the project writes it.
function! s:dut_of(fname) abort
  let l:name = cavim#extras#file_names(a:fname).dut
  return get(filter(empty(cavim#lsp#server()) ? [] : cavim#inst#modules(), 'v:val ==? l:name'), 0, l:name)
endfunction

" Completion: the kind, then a file name.
function! cavim#extras#complete_new_args(lead, line, pos) abort
  let l:before = strpart(a:line, 0, a:pos)
  if l:before =~# '^\s*\S\+\s\+\S*$'
    return filter(['rtl', 'top', 'tb', 'pkg', 'if'], 'v:val =~# "^" . a:lead')
  endif
  let l:line = 'edit ' . a:lead
  return cavim#cmdline#as_typed(getcompletiontype(l:line), getcompletion(l:line, 'cmdline'))
endfunction

" :CvNew {rtl|top|tb|pkg|if} [file], :CvNew file (review item 16).  With a file: open it,
" with that template when it is new or empty.  Without: the current buffer,
" which must be empty and named; `tb` in a file with a module makes the
" testbench of that module.  Returns 1 when a template was expanded.
function! cavim#extras#new_command(args) abort
  try
    return s:new_file_of(a:args)
  finally
    let s:dut = ''
  endtry
endfunction

function! s:new_file_of(args) abort
  let l:a = split(a:args)
  " A file name alone tells the kind by itself, as for :edit.
  if len(l:a) == 1 && has_key(s:kinds, fnamemodify(l:a[0], ':e'))
    call insert(l:a, s:kind_of(fnamemodify(l:a[0], ':t:r'), fnamemodify(l:a[0], ':e')))
  endif
  let l:kind = get(l:a, 0, '')
  " As :edit takes it: $VAR, ~, %, "\ ".
  let l:file = expandcmd(join(l:a[1 :]))
  if l:kind ==# 'tb' && empty(l:file) && (line('$') > 1 || !empty(getline(1))) && !empty(expand('%'))
    let s:dut = cavim#instpath#cursor_module()
    let s:dut = empty(s:dut) ? matchstr(getline(search('\C^\s*module\s\+\h', 'nw')), '\C^\s*module\s\+\zs\h\w*') : s:dut
    let l:file = empty(s:dut) ? '' : cavim#tb#file_for(s:dut)
  endif
  if !empty(l:file) && empty(fnamemodify(l:file, ':e')) && l:file !~# '/$'
    let l:file .= '.sv'
  endif
  let l:ext = fnamemodify(empty(l:file) ? expand('%') : l:file, ':e')
  if index(['rtl', 'top', 'tb', 'pkg', 'if'], l:kind) < 0
    call cavim#ui#error('Usage: :cvnew {rtl|top|tb|pkg|if} [file], or :cvnew file')
    return 0
  endif
  if !exists('*vsnip#anonymous')
    call cavim#ui#error('CvNew: needs vim-vsnip (extras)')
    return 0
  endif
  if empty(l:file) && empty(expand('%'))
    call cavim#ui#error('CvNew: give a file name (:cvnew ' . l:kind . ' name.sv)')
    return 0
  endif
  if index(get(s:kinds, l:ext, []), l:kind) < 0
    call cavim#ui#error('CvNew: no ' . l:kind . ' template for .' . l:ext . ' files'
          \ . (has_key(s:kinds, l:ext) ? ' (' . join(s:kinds[l:ext], ', ') . ')' : ''))
    return 0
  endif
  let l:template = cavim#extras#template_file(l:kind, l:ext)
  if !filereadable(l:template)
    call cavim#ui#error('CvNew: cannot read the template ' . fnamemodify(l:template, ':~'))
    return 0
  endif
  if !empty(l:file)
    if fnamemodify(l:file, ':p') ==# expand('%:p')
      let l:file = ''
    elseif filereadable(l:file) && getfsize(l:file) > 0
      call cavim#ui#open_file(fnamemodify(l:file, ':p'), 'edit')
      call cavim#ui#warn('CvNew: ' . l:file . ' is not empty; no template')
      return 0
    else
      " The BufNewFile handler takes the kind; an existing empty file is
      " filled here.
      let s:pending_kind = l:kind
      call cavim#ui#open_file(fnamemodify(l:file, ':p:.'), 'edit')
      if s:pending_kind ==# ''
        " Vim takes a buffer filled by BufNewFile for unmodified; without this
        " :wa and ZZ would write nothing.
        let &l:modified = 1
        return 1
      endif
      let s:pending_kind = ''
    endif
  endif
  if line('$') > 1 || !empty(getline(1))
    call cavim#ui#error('CvNew: the buffer is not empty; nothing changed')
    return 0
  endif
  let s:pending_kind = l:kind
  call cavim#extras#new_file()
  return 1
endfunction

" ---------------------------------------------------------------------------
" vim-surround: begin/end targets in Verilog buffers (line-wise use: ySSe,
" V…Se; E asks for a block label).
" ---------------------------------------------------------------------------
function! s:post_vim_surround(cfg) abort
  augroup cavim_extras_surround
    autocmd!
    autocmd FileType verilog,systemverilog call cavim#extras#surround_targets()
  augroup END
endfunction

function! cavim#extras#surround_targets() abort
  let b:surround_{char2nr('e')} = "begin\n\r\nend"
  let b:surround_{char2nr('E')} = "begin : \1label: \1\n\r\nend : \1\1"
endfunction

" ---------------------------------------------------------------------------
" vim-easy-align: ga{motion}{delim}; Verilog delimiters for // comments,
" .port (signal) connections and their closing parenthesis.
" ---------------------------------------------------------------------------
function! s:post_vim_easy_align(cfg) abort
  let l:delims = {
        \ '/': {'pattern': '//\+\|/\*\|\*/', 'delimiter_align': 'l',
        \       'ignore_groups': ['!Comment']},
        \ '(': {'pattern': '^\s*\.\w\+\s*\zs(', 'left_margin': 1,
        \       'right_margin': 0, 'stick_to_left': 0},
        \ ')': {'pattern': ')\ze\s*,\=\s*\%(//.*\)\=$', 'left_margin': 0,
        \       'right_margin': 0, 'stick_to_left': 0},
        \ }
  let g:easy_align_delimiters = extend(l:delims, get(g:, 'easy_align_delimiters', {}))
  if a:cfg.mappings
    call s:map('nx', 'ga', '<Plug>(EasyAlign)')
  endif
endfunction

" ---------------------------------------------------------------------------
" vim-signify
" ---------------------------------------------------------------------------
function! s:pre_vim_signify(cfg) abort
  " Below yegappan/lsp diagnostics (10 - severity) so errors stay visible.
  let g:signify_priority = get(g:, 'signify_priority', 5)
  " One probe job per VCS per buffer: only the ones RTL sites use.
  if !exists('g:signify_skip')
    let g:signify_skip = {'vcs': {'allow': ['git', 'svn', 'hg', 'perforce']}}
  endif
endfunction

function! s:post_vim_signify(cfg) abort
  " Large files (netlists, generated RTL) make signify's diff parsing block
  " Vim for seconds to minutes; skip them.
  let g:signify_skip_filename = get(g:, 'signify_skip_filename', {})
  augroup cavim_extras_signify
    autocmd!
    autocmd BufReadPre * call s:signify_size_check(expand('<afile>:p'))
  augroup END
endfunction

" Paths we put in g:signify_skip_filename for their size; the user's own
" entries are never touched, ours go again when the file shrinks (EX-06).
let s:size_skipped = {}

function! s:signify_size_check(path) abort
  let l:limit = cavim#config().extras.signify_max_bytes
  let l:key = resolve(a:path)
  let l:big = l:limit > 0 && getfsize(a:path) > l:limit
  if l:big && !has_key(g:signify_skip_filename, l:key)
    let g:signify_skip_filename[l:key] = 1
    let s:size_skipped[l:key] = 1
  elseif !l:big && has_key(s:size_skipped, l:key)
    call remove(s:size_skipped, l:key)
    silent! call remove(g:signify_skip_filename, l:key)
  endif
endfunction

function! cavim#extras#signify_size_skipped() abort
  return sort(keys(s:size_skipped))
endfunction

" ---------------------------------------------------------------------------
" fzf / fzf.vim (+ bundled rg)
" ---------------------------------------------------------------------------
function! s:pre_fzf(cfg) abort
  " File list from rg: skips .svn/.git and hidden files, honours ignore files
  " and the bundled ripgreprc excludes (fzf's own walker lists .svn/).
  if empty($FZF_DEFAULT_COMMAND) && executable('rg')
    let $FZF_DEFAULT_COMMAND = 'rg --files'
  endif
  if empty($RIPGREP_CONFIG_PATH)
    let $RIPGREP_CONFIG_PATH = s:root . '/etc/ripgreprc'
  endif
  " fzf runs preview/reload commands with $SHELL -c; with tcsh that rereads
  " ~/.cshrc each time and breaks the { …; } groups fzf.vim uses.
  if $FZF_DEFAULT_OPTS !~# '--with-shell' && executable('bash')
    let $FZF_DEFAULT_OPTS = '--with-shell="bash -c" ' . $FZF_DEFAULT_OPTS
  endif
endfunction

function! s:post_fzf_vim(cfg) abort
  if a:cfg.mappings
    call s:map('n', '<C-p>', ':Files<CR>')
    call s:map('n', '<Leader>b', ':Buffers<CR>')
    call s:map('n', '<Leader>g', ':RG<CR>')
    call s:map('n', '<Leader>G', ':Rg <C-R><C-W><CR>')
  endif
endfunction

" vim: tabstop=8 shiftwidth=2 softtabstop=2 noexpandtab

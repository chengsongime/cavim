" Cavim — LSP transport helpers.
"
" The heavy lifting is done by the lazyverilog-lsp server.  This file only
" talks to it through yegappan/lsp (the client plugin), applies workspace
" edits, and keeps the server's view of modified buffers up to date.
"
" Server object: yegappan/lsp stores it per buffer; lsp#lsp#Server() returns
" the one for the current buffer.  We also cache the last cavim server
" so custom commands work from scratch buffers (RtlTree, Interface, ...).

if exists('g:autoloaded_cavim_lsp')
  finish
endif
let g:autoloaded_cavim_lsp = 1

let s:server = {}

" ---------------------------------------------------------------------------
" Server lookup / registration
" ---------------------------------------------------------------------------

function! cavim#lsp#server() abort
  if exists('*lsp#lsp#Server')
    try
      let l:srv = lsp#lsp#Server()
      if type(l:srv) == v:t_dict && !empty(l:srv) && get(l:srv, 'name', '') ==# 'lazyverilog'
        let s:server = l:srv
        return l:srv
      endif
    catch
    endtry
  endif
  return s:server
endfunction

" The functions of the server: in a Dict of their own in the client this plugin
" comes with (scripts/extras/patches/lsp/), in the server itself upstream.
function! cavim#lsp#functions() abort
  let l:srv = cavim#lsp#server()
  return get(l:srv, 'fn', l:srv)
endfunction

" Remember the server when yegappan/lsp attaches it to a buffer.  Called from
" the User LspAttached autocmd in plugin/cavim.vim.
function! cavim#lsp#remember_server() abort
  let l:ctx = get(g:, 'LspAttachedContext', {})
  let l:names = get(l:ctx, 'servers', [])
  if index(l:names, 'lazyverilog') >= 0
    call cavim#lsp#server()
    call cavim#lsp#sync_workspace(get(l:ctx, 'bufnr', bufnr('%')))
    call cavim#fold#request(get(l:ctx, 'bufnr', bufnr('%')))
    call cavim#preproc#schedule(get(l:ctx, 'bufnr', bufnr('%')))
    " Behind the message of opening the file.
    call timer_start(0, {-> cavim#toml#tell(get(l:ctx, 'bufnr', bufnr('%')))})
  endif
endfunction

" A real VCS marker, not just a directory with that name (a stray empty
" /tmp/.git must not turn /tmp into a project).
function! s:is_checkout_marker(p) abort
  let l:name = fnamemodify(a:p, ':t')
  if l:name ==# '.git'
    return filereadable(a:p) || filereadable(a:p . '/HEAD')
  elseif l:name ==# '.svn'
    return filereadable(a:p . '/wc.db')
  elseif l:name ==# '.hg'
    return filereadable(a:p . '/requires') || filereadable(a:p . '/00changelog.i')
  endif
  return isdirectory(a:p) || filereadable(a:p)
endfunction

" Nearest version-control checkout (root_markers) above path, or '' when
" there is none or it is the home directory, one of its ancestors, or '/'.
" Same rule as the Neovim plugin: a dotfiles repo in $HOME is not a design.
function! cavim#lsp#checkout_root(path) abort
  let l:dir = fnamemodify(a:path, ':p:h')
  let l:markers = get(cavim#config(), 'root_markers', ['.git', '.hg', '.svn'])
  let l:root = ''
  while 1
    for l:m in l:markers
      if s:is_checkout_marker(l:dir . '/' . l:m)
        let l:root = l:dir
        break
      endif
    endfor
    let l:parent = fnamemodify(l:dir, ':h')
    if !empty(l:root) || l:parent ==# l:dir
      break
    endif
    let l:dir = l:parent
  endwhile
  if empty(l:root) || l:root ==# '/'
    return ''
  endif
  let l:home = substitute(fnamemodify(expand('~'), ':p'), '/$', '', '')
  if l:home ==# l:root || stridx(l:home . '/', l:root . '/') == 0
    return ''
  endif
  return l:root
endfunction

" Make the buffer's checkout a workspace folder of the server, so the server
" indexes the whole checkout (implicit project) whatever directory Vim was
" started in.  yegappan/lsp starts with cwd as the only folder; a cwd folder
" inside the checkout is dropped, otherwise only that subtree would be indexed.
function! cavim#lsp#sync_workspace(bnr) abort
  let l:srv = cavim#lsp#server()
  if empty(l:srv) || !has_key(cavim#lsp#functions(), 'addWorkspaceFolder')
    return
  endif
  let l:root = cavim#lsp#checkout_root(bufname(a:bnr))
  if empty(l:root)
    return
  endif
  let l:folder = l:root . '/'
  let l:folders = get(l:srv, 'workspaceFolders', [])
  if index(l:folders, l:folder) < 0
    call cavim#lsp#functions().addWorkspaceFolder(l:folder)
  endif
  for l:f in copy(get(l:srv, 'workspaceFolders', []))
    if l:f !=# l:folder && stridx(l:f, l:folder) == 0
      call cavim#lsp#functions().removeWorkspaceFolder(l:f)
    endif
  endfor
endfunction

function! cavim#lsp#is_attached(...) abort
  let l:bnr = a:0 ? a:1 : bufnr('%')
  let l:srv = cavim#lsp#server()
  if empty(l:srv)
    return 0
  endif
  " A server process can serve several buffers; check the buffer's server list.
  try
    let l:servers = lsp#buffer#BufLspServersGet(l:bnr)
    for l:item in l:servers
      if type(l:item) == v:t_dict && get(l:item, 'name', '') ==# 'lazyverilog'
        return 1
      endif
    endfor
  catch
  endtry
  return 0
endfunction

" Whether a server runs, for whichever buffer.
function! cavim#lsp#has_server() abort
  let l:srv = cavim#lsp#server()
  return !empty(l:srv) && get(l:srv, 'running', 1) ? 1 : 0
endfunction

" Whether the current buffer (or buffer a:1) is one that a running server has: for
" commands that would take no answer for a clean file.  Without a server they say that.
function! cavim#lsp#handles_buffer(...) abort
  let l:srv = cavim#lsp#server()
  return empty(l:srv) || !get(l:srv, 'running', 1) || cavim#lsp#is_attached(a:0 ? a:1 : bufnr('%'))
endfunction

" ---------------------------------------------------------------------------
" JSON-RPC helpers (synchronous)
" ---------------------------------------------------------------------------

" We run the async API (rpc_a) and wait for its callback instead of using
" yegappan/lsp's synchronous rpc(): a blocking ch_evalexpr() can swallow an
" unrelated server notification (e.g. publishDiagnostics) that arrives during
" the wait, while the async path routes every message correctly.
let s:pending = {}
let s:next_reqid = 1

function! cavim#lsp#rpc_cb(reqid, lspserver, result, error) abort
  if has_key(s:pending, a:reqid)
    let l:p = s:pending[a:reqid]
    let l:p.done = 1
    let l:p.result = a:result
    let l:p.error = a:error
  endif
endfunction

" Returns the raw reply dict ({'result': ...} or {'error': ...}) or
" {'error': {'message': ...}} on transport failure.
function! cavim#lsp#rpc(method, params, ...) abort
  let l:opts = a:0 ? a:1 : {}
  let l:srv = cavim#lsp#server()
  if empty(l:srv)
    return {'error': {'message': 'no Cavim LSP client attached'}}
  endif
  let l:timeout = get(l:opts, 'timeout', 30000)
  let l:reqid = s:next_reqid
  let s:next_reqid += 1
  let s:pending[l:reqid] = {'done': 0, 'result': v:null, 'error': {}}
  try
    let l:sent = cavim#lsp#functions().rpc_a(a:method, a:params, function('cavim#lsp#rpc_cb', [l:reqid]))
  catch
    call remove(s:pending, l:reqid)
    return {'error': {'message': a:method . ' failed: ' . v:exception}}
  endtry
  if l:sent < 0
    call remove(s:pending, l:reqid)
    return {'error': {'message': a:method . ' failed (server not running, :LspServer restart starts it)'}}
  endif
  let l:start = reltime()
  while !s:pending[l:reqid].done && reltimefloat(reltime(l:start)) * 1000 < l:timeout
    if s:given_up(l:start)
      call remove(s:pending, l:reqid)
      call cavim#lsp#notify('$/cancelRequest', {'id': l:sent})
      throw 'cavim: given up'
    endif
    if job_status(l:srv.job) !=# 'run'
      call remove(s:pending, l:reqid)
      return {'error': {'message': a:method . ' failed (the server exited)'}}
    endif
    sleep 1m
  endwhile
  if s:told
    let s:told = 0
    redraw | echo ''
  endif
  let l:p = s:pending[l:reqid]
  call remove(s:pending, l:reqid)
  if !l:p.done
    call cavim#lsp#notify('$/cancelRequest', {'id': l:sent})
    return {'error': {'message': a:method . ' timed out after ' . l:timeout . ' ms'}, 'timeout': 1}
  endif
  if !empty(l:p.error)
    return {'error': l:p.error}
  endif
  return {'result': l:p.result}
endfunction

" Run function a:func, which only looks something up, with the arguments that
" follow.  A key pressed while it waits for the server gives it up and does what
" that key does: a large design takes seconds to elaborate the first time, and
" Vim must not hang meanwhile.
let s:browsing = 0
function! cavim#lsp#browse(func, ...) abort
  let l:outer = s:browsing
  let s:browsing = 1
  try
    return call(a:func, a:000)
  catch /^cavim: given up$/
    let s:told = 0
    redraw | echo ''
  finally
    let s:browsing = l:outer
  endtry
endfunction

" What comes without a key.  The end of the click that asked, too: a row of a menu is
" taken when the button goes down.  (The last three bytes: before them stand
" Ctrl and how many clicks.)
let s:no_keys = ["\<CursorHold>", "\<MouseMove>", "\<FocusGained>", "\<FocusLost>", "\<Ignore>",
      \ "\<LeftRelease>", "\<LeftDrag>", "\<MiddleRelease>", "\<RightRelease>"]

function! s:given_up(start) abort
  " Not for the rest of a mapping, a macro or :normal: nobody pressed that now.
  " Without a terminal there are no keys either, looking for one ends Vim.
  if !s:browsing || state('m') !=# '' || !(has('ttyin') || has('gui_running'))
    return 0
  endif
  let l:key = getchar(1)
  if l:key is 0x80 || type(l:key) == v:t_string
    " Looking alone does not tell which special key: take it, and put it back (not as
    " typed into a macro that is recorded: taking it did that).
    let l:key = getchar(0)
    if type(l:key) != v:t_string || index(s:no_keys, l:key[-3 :]) < 0
      call feedkeys(type(l:key) == v:t_string ? l:key : nr2char(l:key), reg_recording() ==# '' ? 'it' : 'i')
      return 1
    endif
  elseif l:key != 0
    return 1
  endif
  if !s:told && reltimefloat(reltime(a:start)) > 0.3
    let s:told = 1
    echo 'Cavim: waiting for the server (any key: give up)'
  endif
  return 0
endfunction
let s:told = 0

function! cavim#lsp#notify(method, params) abort
  let l:srv = cavim#lsp#server()
  if empty(l:srv)
    return 0
  endif
  try
    call cavim#lsp#functions().sendNotification(a:method, a:params)
    return 1
  catch
    return 0
  endtry
endfunction

" Execute a server-side workspace command.  Returns:
"   {'ok': 1, 'result': <decoded result>}  on success
"   {'ok': 0, 'error': '...'}              on failure
function! cavim#lsp#execute(command, args, ...) abort
  let l:reply = cavim#lsp#rpc('workspace/executeCommand',
        \ {'command': a:command, 'arguments': a:args}, extend({'handleError': 0}, a:0 ? a:1 : {}))
  if has_key(l:reply, 'error')
    let l:msg = get(l:reply.error, 'message', 'request failed')
    return {'ok': 0, 'error': l:msg}
  endif
  return {'ok': 1, 'result': get(l:reply, 'result', v:null)}
endfunction

" Whether the server has command lazyverilog.<name>: an older one may not.
function! cavim#lsp#has_command(name) abort
  let l:caps = get(cavim#lsp#server(), 'caps', {})
  return index(get(get(l:caps, 'executeCommandProvider', {}), 'commands', []), 'lazyverilog.' . a:name) >= 0
endfunction

" Let the server look for project files that something else changed (git, a
" generator, another editor): this client watches none.  With wait, come back
" when its index has them; otherwise do not hold Vim up.  Returns how many
" changed (0 when not waited for).
function! cavim#lsp#refresh_files(wait) abort
  if !cavim#lsp#has_command('refreshFiles')
    return 0
  endif
  if a:wait
    let l:r = cavim#lsp#execute('lazyverilog.refreshFiles', [1])
    return s:refreshed(l:r.ok ? l:r.result : {})
  endif
  try
    call cavim#lsp#functions().rpc_a('workspace/executeCommand',
          \ {'command': 'lazyverilog.refreshFiles', 'arguments': [0]},
          \ {_srv, result, _error -> s:refreshed(result)})
  catch
  endtry
  return 0
endfunction

function! s:refreshed(result) abort
  let l:n = type(a:result) == v:t_dict ? get(a:result, 'changed', 0) : 0
  if l:n > 0
    call cavim#index#invalidate()
  endif
  return l:n
endfunction

" After an event that says files may have changed.  Several come at once (one
" for each buffer git changed): one look for all of them.
let s:refresh_timer = -1
function! cavim#lsp#refresh_files_soon() abort
  if !empty(s:server)
    call timer_stop(s:refresh_timer)
    let s:refresh_timer = timer_start(200, {-> cavim#lsp#refresh_files(0)})
  endif
endfunction

" ---------------------------------------------------------------------------
" URI helpers
" ---------------------------------------------------------------------------

" The same spelling as the client's (lsp#util#LspFileToUri): the bytes of a
" character are escaped one by one.
function! cavim#lsp#uri_from_fname(fname) abort
  let l:path = fnamemodify(a:fname, ':p')
  return 'file://' . substitute(l:path, '[^A-Za-z0-9/._~:-]', '\=s:escape(submatch(0))', 'g')
endfunction

function! s:escape(char) abort
  return join(map(range(strlen(a:char)), 'printf("%%%02X", char2nr(a:char[v:val]))'), '')
endfunction

function! cavim#lsp#fname_from_uri(uri) abort
  if stridx(a:uri, '%') < 0
    return stridx(a:uri, 'file://') == 0 ? a:uri[7:] : a:uri
  endif
  let l:path = substitute(a:uri, '\C^file://', '', '')
  " printf() makes a byte of each, together they are the UTF-8 text.
  return substitute(l:path, '%\(\x\x\)', '\=printf("%c", str2nr(submatch(1), 16))', 'g')
endfunction

" The URI the client opened the buffer with, not one made of its name now (see
" patches/lsp/0012-document-uri.patch).
function! cavim#lsp#buffer_uri(...) abort
  let l:bnr = a:0 ? a:1 : bufnr('%')
  try
    return lsp#util#LspBufnrToUri(l:bnr)
  catch /^Vim\%((\a\+)\)\=:E117:/
    return cavim#lsp#uri_from_fname(bufname(l:bnr))
  endtry
endfunction

" ---------------------------------------------------------------------------
" Files on disk
" ---------------------------------------------------------------------------

" The buffer of a file, -1 for none.  bufnr() with a name takes it for a pattern
" and falls back to a buffer whose name only begins with it: mid.sv.txt for
" mid.sv, foo.vh for foo.v.
function! cavim#lsp#file_bufnr(fname) abort
  return !empty(a:fname) && bufexists(a:fname) ? bufadd(a:fname) : -1
endfunction

" The lines of a file as they are, or would be, in a Vim buffer: GBK and other
" text converted, no byte order mark, no CR in a DOS file.  readfile() gives
" the bytes, and those are neither what a buffer is compared with nor what the
" server's columns count.
function! cavim#lsp#file_lines(fname) abort
  let l:bnr = cavim#lsp#file_bufnr(a:fname)
  " Binary: readfile() would take CRs off a file that has them in some lines.
  let l:lines = filereadable(a:fname) ? readfile(a:fname, 'b') : []
  let l:ends = l:lines[: -2]
  if !empty(l:lines) && empty(l:lines[-1])
    call remove(l:lines, -1)
  endif
  if l:bnr > 0 && bufloaded(l:bnr)
    let l:enc = getbufvar(l:bnr, '&fileencoding')
    let l:dos = getbufvar(l:bnr, '&fileformat') ==# 'dos'
    let l:bom = getbufvar(l:bnr, '&bomb')
  else
    let l:enc = s:file_encoding(l:lines)
    let l:dos = !empty(l:ends) && l:ends[0][-1:] ==# "\r" && indexof(l:ends, 'v:val[-1:] !=# "\r"') < 0
    let l:bom = &fileencodings =~# 'ucs-bom'
  endif
  if l:dos
    " (Without a pattern: a netlist has 200,000 lines.)
    call map(l:lines, 'v:val[-1:] ==# "\r" ? v:val[: -2] : v:val')
  endif
  if l:bom && !empty(l:lines) && strpart(l:lines[0], 0, 3) ==# "\xef\xbb\xbf"
    let l:lines[0] = strpart(l:lines[0], 3)
  endif
  call s:convert(l:lines, l:enc)
  return empty(l:lines) ? [''] : l:lines
endfunction

" Lines a:lines from readfile() as a Vim buffer would show them.
function! cavim#lsp#decode(lines) abort
  return s:convert(a:lines, s:file_encoding(a:lines))
endfunction

function! s:convert(lines, enc) abort
  if empty(a:enc) || a:enc ==# &encoding
    return a:lines
  endif
  return map(a:lines, {_, l -> l =~# '[^\x01-\x7f]' ? iconv(l, a:enc, &encoding) : l})
endfunction

" The encoding Vim would read lines a:lines with, by 'fileencodings': the first
" one all of them are valid in.  '' for text that needs no conversion.
function! s:file_encoding(lines) abort
  " (Any other byte becomes two: ten times as fast as a search in a large netlist.)
  let l:all = join(a:lines, '')
  if strlen(iconv(l:all, 'latin1', 'utf-8')) == strlen(l:all)
    return ''
  endif
  let l:text = join(filter(copy(a:lines), {_, l -> l =~# '[^\x01-\x7f]'}), "\n")
  for l:enc in split(&fileencodings, ',')
    if l:enc ==# 'ucs-bom'
      " Of UTF-8 text, which the next one finds.
    elseif l:enc ==# 'utf-8' || (l:enc ==# 'default' && &encoding ==# 'utf-8')
      " A byte that is no UTF-8 reads as the character of that number.
      if list2str(str2list(l:text, 1), 1) ==# l:text
        return 'utf-8'
      endif
    elseif iconv(iconv(l:text, l:enc, &encoding), &encoding, l:enc) ==# l:text
      return l:enc
    endif
  endfor
  return ''
endfunction

" ---------------------------------------------------------------------------
" UTF-16 <-> byte column conversion (for a server that uses UTF-16 units)
" ---------------------------------------------------------------------------

function! cavim#lsp#utf16_to_byte(line, units) abort
  if a:units <= 0
    return 0
  endif
  let l:seen = 0
  let l:idx = 0
  for l:ch in split(a:line, '\zs')
    let l:w = char2nr(l:ch) >= 0x10000 ? 2 : 1
    if l:seen + l:w > a:units
      break
    endif
    let l:seen += l:w
    let l:idx += len(l:ch)
  endfor
  return l:idx
endfunction

function! cavim#lsp#byte_to_utf16(line, bytecol) abort
  let l:prefix = strpart(a:line, 0, a:bytecol)
  let l:units = 0
  for l:ch in split(l:prefix, '\zs')
    let l:units += char2nr(l:ch) >= 0x10000 ? 2 : 1
  endfor
  return l:units
endfunction

" Column conversion for the encoding the server negotiated (posEncoding:
" 8 = UTF-8 bytes, which this server picks with yegappan/lsp; 16 = UTF-16
" units, the LSP default; 32 = characters).  Positions in every server reply,
" our own commands' WorkspaceEdits included, use it.
function! s:pos_encoding() abort
  return get(cavim#lsp#server(), 'posEncoding', 16)
endfunction

function! cavim#lsp#col_to_byte(line, col) abort
  let l:enc = s:pos_encoding()
  if l:enc == 8
    return max([0, min([a:col, strlen(a:line)])])
  elseif l:enc == 32
    return a:col <= 0 ? 0 : (a:col >= strchars(a:line) ? strlen(a:line) : byteidx(a:line, a:col))
  endif
  return cavim#lsp#utf16_to_byte(a:line, a:col)
endfunction

function! cavim#lsp#byte_to_col(line, bytecol) abort
  let l:enc = s:pos_encoding()
  if l:enc == 8
    return max([0, min([a:bytecol, strlen(a:line)])])
  elseif l:enc == 32
    return strchars(strpart(a:line, 0, a:bytecol))
  endif
  return cavim#lsp#byte_to_utf16(a:line, a:bytecol)
endfunction

" ---------------------------------------------------------------------------
" Text edits
" ---------------------------------------------------------------------------

" Pure helper: apply LSP TextEdits (0-based lines, UTF-16 columns) to a list
" of lines and return the new list.  has_eol is the buffer's 'eol' flag
" (default 1): LSP documents carry the trailing newline, whereas Vim keeps it
" in 'eol' and not as an empty last line.
function! cavim#lsp#apply_text_edits_to_lines(lines, edits, ...) abort
  let l:has_eol = a:0 ? (a:1 ? 1 : 0) : 1
  " The document's lines: one trailing newline is an empty line at the end.
  let l:lines = empty(a:lines) ? [''] : a:lines
  if l:has_eol
    let l:lines = l:lines + ['']
  endif
  let l:last = len(l:lines) - 1

  let l:conv = []
  for l:e in a:edits
    let l:pos = []
    for l:p in [l:e.range.start, l:e.range.end]
      let l:lnum = get(l:p, 'line', 0)
      if l:lnum > l:last
        call extend(l:pos, [l:last, strlen(l:lines[l:last])])
      else
        call extend(l:pos, [l:lnum,
              \ cavim#lsp#col_to_byte(l:lines[l:lnum], get(l:p, 'character', 0))])
      endif
    endfor
    call add(l:conv, l:pos + [get(l:e, 'newText', '')])
  endfor
  call sort(l:conv, function('s:cmp_edit'))

  " Front to back: the lines up to the edit, then its text.  l:tail is the
  " line being put together, [l:cl, l:cb] the first byte not copied yet.
  let l:new = []
  let l:tail = ''
  let [l:cl, l:cb] = [0, 0]
  for [l:sl, l:sb, l:el, l:eb, l:text] in l:conv
    if l:sl > l:cl
      call add(l:new, l:tail . strpart(l:lines[l:cl], l:cb))
      if l:sl > l:cl + 1
        call extend(l:new, l:lines[l:cl + 1 : l:sl - 1])
      endif
      let l:tail = strpart(l:lines[l:sl], 0, l:sb)
    elseif l:sl == l:cl && l:sb > l:cb
      let l:tail .= strpart(l:lines[l:cl], l:cb, l:sb - l:cb)
    endif
    let l:parts = split(l:text, "\n", 1)
    let l:tail .= l:parts[0]
    if len(l:parts) > 1
      call add(l:new, l:tail)
      let l:tail = remove(l:parts, -1)
      call extend(l:new, l:parts[1:])
    endif
    if l:el > l:cl || (l:el == l:cl && l:eb > l:cb)
      let [l:cl, l:cb] = [l:el, l:eb]
    endif
  endfor
  call add(l:new, l:tail . strpart(l:lines[l:cl], l:cb))
  if l:cl < l:last
    call extend(l:new, l:lines[l:cl + 1 :])
  endif

  " Back to Vim's line list: the trailing newline is 'eol' again.
  if len(l:new) > 1 && empty(l:new[-1])
    call remove(l:new, -1)
  endif
  return l:new
endfunction

" By start.  At the same place insertions come first (the server lists the
" declaration of a wire after the instance it goes in front of), otherwise the
" order of the array stays (LSP).
function! s:cmp_edit(a, b) abort
  for l:i in range(2)
    if a:a[l:i] != a:b[l:i]
      return a:a[l:i] < a:b[l:i] ? -1 : 1
    endif
  endfor
  return (a:a[0:1] != a:a[2:3]) - (a:b[0:1] != a:b[2:3])
endfunction

function! cavim#lsp#apply_text_edits_buf(bnr, edits, ...) abort
  if empty(a:edits)
    return 0
  endif
  let l:lines = getbufline(a:bnr, 1, '$')
  if empty(l:lines)
    let l:lines = ['']
  endif
  let l:eol = getbufvar(a:bnr, '&eol')
  let l:new = cavim#lsp#apply_text_edits_to_lines(l:lines, a:edits, l:eol)
  return cavim#lsp#replace_changed_lines(a:bnr, l:lines, l:new, a:0 && a:1)
endfunction

" Replace only the lines that differ between old and new: a whole-file format
" returns one edit spanning the file, and rewriting every line costs time,
" undo memory, marks and folds.  Returns 1 when the buffer changed.  a:1: most of
" the change is blanks, so the cursors stay on their characters (s:places()).
function! cavim#lsp#replace_changed_lines(bnr, old, new, ...) abort
  let l:lists = [a:old, a:new]
  if match(a:old, "\n") >= 0 || match(a:new, "\n") >= 0
    " a NUL in the file: diff() would take it for a line break
    call map(l:lists, {_, l -> map(copy(l), {_, v -> tr(v, "\n", "\r")})})
  endif
  let l:hunks = diff(l:lists[0], l:lists[1], {'output': 'indices'})
  if empty(l:hunks)
    return 0
  endif
  call map(l:hunks, '[v:val.from_idx, v:val.from_count,
        \ v:val.to_count > 0 ? a:new[v:val.to_idx : v:val.to_idx + v:val.to_count - 1] : []]')
  let l:places = a:0 && a:1 ? s:places(a:bnr, l:hunks, a:new) : []
  " Back to front, so that the line numbers of the hunks to come stay right.
  for l:h in reverse(l:hunks)
    call s:replace_lines(a:bnr, l:h[0], l:h[1], l:h[2])
  endfor
  call s:go_back(l:places)
  call setbufvar(a:bnr, '&modified', 1)
  return 1
endfunction

" The a:count lines behind line a:first become the lines a:new.
function! s:replace_lines(bnr, first, count, new) abort
  let l:len = len(a:new)
  let l:common = min([a:count, l:len])
  if l:len > l:common
    call appendbufline(a:bnr, a:first + l:common, a:new[l:common :])
  elseif a:count > l:common
    silent call deletebufline(a:bnr, a:first + l:common + 1, a:first + a:count)
  endif
  if l:common > 1
    " The last one first: the range of changed lines the LSP client keeps
    " grows once instead of with every line.
    call setbufline(a:bnr, a:first + l:common, a:new[l:common - 1])
  endif
  if l:common > 0
    call setbufline(a:bnr, a:first + 1, l:len > l:common ? a:new[: l:common - 1] : a:new)
  endif
endfunction

" The text of lines without its blanks.
function! s:solid(lines) abort
  return substitute(join(a:lines, "\n"), '\%#=1[[:space:]]\+', '', 'g')
endfunction

" [index of the line, byte] of character number a:nr (from 0, blanks do not
" count) of lines; an index of -1 when they have fewer.
function! s:find_char(lines, nr) abort
  let l:left = a:nr
  for l:step in [512, 1]
    let l:at = l:step == 1 && exists('l:at') ? l:at : 0
    while l:at < len(a:lines)
      let l:n = strchars(s:solid(a:lines[l:at : l:at + l:step - 1]), 1)
      if l:n > l:left
        break
      endif
      let l:left -= l:n
      let l:at += l:step
    endwhile
    if l:at >= len(a:lines)
      return [-1, 0]
    endif
  endfor
  return [l:at, match(a:lines[l:at], '[^[:space:]]', 0, l:left + 1)]
endfunction

" Where the cursor in each window of the buffer belongs after a format, which
" moves its text to other lines: to the same character and on the same row of the
" window.  hunks: [[lines before it, number of old lines, new lines], ...]; new:
" the whole text, when it is there.  Nothing for a place that Vim keeps itself or
" that has other text now.
function! s:places(bnr, hunks, new) abort
  let l:out = []
  for l:win in win_findbuf(a:bnr)
    let [l:line, l:col] = [line('.', l:win), col('.', l:win) - 1]
    let l:shift = 0  " by the hunks above
    let l:to = [-1, 0]
    for [l:first, l:count, l:new] in a:hunks
      if l:first >= l:line
        break
      elseif l:first + l:count < l:line
        let l:shift += len(l:new) - l:count
        continue
      endif
      let l:to = s:same_char(getbufline(a:bnr, l:first + 1, l:line), l:new, l:col)
      if l:to[0] >= 0
        let l:to[0] += l:first + l:shift
      elseif !empty(a:new)
        let l:to = s:same_char(getbufline(a:bnr, 1, l:line), a:new, l:col)
      endif
      break
    endfor
    let l:row = l:line - line('w0', l:win)
    let l:lnum = l:to[0] >= 0 ? l:to[0] + 1 : l:line + l:shift
    call add(l:out, [l:win, {'topline': max([1, l:lnum - l:row])}
          \ ->extend(l:to[0] < 0 ? {} : {'lnum': l:lnum, 'col': l:to[1], 'curswant': l:to[1]})])
  endfor
  return l:out
endfunction

" [index of the line, byte] in the lines new of the character at byte col of the
" last one of the lines old.
function! s:same_char(old, new, col) abort
  let l:last = a:old[-1]
  let l:before = s:solid(a:old[: -2] + [strpart(l:last, 0, a:col)])
  if strpart(s:solid(a:new), 0, strlen(l:before)) !=# l:before
    return [-1, 0]
  endif
  let l:nr = strchars(l:before, 1)
  if strpart(l:last, a:col) =~# '[^[:space:]]'
    let [l:at, l:byte] = s:find_char(a:new, l:nr)
    " In front of the text of its line it stays in that column.
    return l:at >= 0 && strpart(l:last, 0, a:col) !~# '[^[:space:]]' && match(a:new[l:at], '[^[:space:]]') == l:byte
          \ ? [l:at, min([a:col, l:byte])] : [l:at, l:byte]
  endif
  " Behind all text of its line, or on an empty one.
  let [l:at, l:byte] = l:nr > 0 ? s:find_char(a:new, l:nr - 1) : [-1, 0]
  if l:last !~# '[^[:space:]]' && get(a:new, l:at + 1, 'x') !~# '[^[:space:]]'
    return [l:at + 1, 0]
  endif
  return l:at < 0 ? [-1, 0] : [l:at, l:byte + 1]
endfunction

function! s:go_back(places) abort
  for [l:win, l:view] in a:places
    call win_execute(l:win, 'call winrestview(' . string(l:view) . ')')
  endfor
endfunction

" A hunk of cavim#lsp#apply_lines() as an LSP text edit, of a text of a:count lines.
function! s:hunk_edit(hunk, count) abort
  let l:text = a:hunk.lines > 0 ? a:hunk.text . "\n" : ''
  return {'range': {'start': {'line': a:hunk.first, 'character': 0},
        \ 'end': {'line': a:hunk.first + a:hunk.count, 'character': 0}},
        \ 'newText': (a:hunk.first >= a:count ? "\n" : '') . l:text}
endfunction

" Apply what lazyverilog.format answers with 'lines': [{'first': 0-based line,
" 'count': old lines, 'lines': number of new ones, 'text': them}, ...] in file
" order, of a text of a:count lines.  Like cavim#lsp#apply_workspace_edit(...,
" 'format') otherwise.
function! cavim#lsp#apply_lines(bnr, hunks, count) abort
  let g:cavim_last_apply = {'saved': [], 'unsaved': [], 'failed': [], 'aborted': ''}
  if a:count != getbufinfo(a:bnr)[0].linecount
    let g:cavim_last_apply.aborted = 'blocked'
    call cavim#ui#error('Format: the text has changed since, nothing done')
    return -1
  endif
  let g:cavim_last_apply.aborted = s:edit_refused([[cavim#lsp#buffer_uri(a:bnr), map(copy(a:hunks), 's:hunk_edit(v:val, a:count)')]])
  if !empty(g:cavim_last_apply.aborted)
    call cavim#ui#warn('Format cancelled, nothing was changed')
    return -1
  endif
  let l:hunks = map(copy(a:hunks), '[v:val.first, v:val.count, v:val.lines > 0 ? split(v:val.text, "\n", 1) : []]')
  let l:places = s:places(a:bnr, l:hunks, [])
  for l:h in reverse(l:hunks)
    call s:replace_lines(a:bnr, l:h[0], l:h[1], l:h[2])
  endfor
  call s:go_back(l:places)
  if !empty(a:hunks)
    call setbufvar(a:bnr, '&modified', 1)
  endif
  call cavim#lsp#sync_buffer(a:bnr)
  return 1
endfunction

" Apply a WorkspaceEdit ({'changes': {uri: [TextEdit]}} or 'documentChanges').
" Returns the number of files touched, or -1 when nothing was changed because
" a preflight check failed or the user cancelled.
"
" The files are written back by default (option autowrite_workspace_edits),
" since code generation actions usually modify several project files at
" once.  An edit is saved whole or not at all: when one of its files is the
" current buffer or shown in a window, every file keeps its change in its
" buffer (:wall saves them together), so quitting without saving never
" leaves half of the edit on disk.  Before anything is changed, each of those
" files is checked: read-only, missing or not modifiable, or changed on disk
" since it was loaded, aborts the whole edit; a buffer holding the user's own
" unsaved changes is only saved after the user agrees, and so is a file that
" another running Vim has open.  Buffers are written
" with :write (never writefile()), so Vim knows the new file time (no W11)
" and the file format is kept.  The outcome is kept in
" g:cavim_last_apply = {'saved', 'unsaved', 'failed', 'aborted'} and
" failures are reported per file.  a:2: the caller ends with a message of its own,
" which says with cavim#lsp#unsaved_note() what is not saved.
function! cavim#lsp#apply_workspace_edit(edit, ...) abort
  let l:report = {'saved': [], 'unsaved': [], 'failed': [], 'aborted': ''}
  let g:cavim_last_apply = l:report
  if type(a:edit) != v:t_dict
    return 0
  endif
  let l:groups = []
  if has_key(a:edit, 'changes') && type(a:edit.changes) == v:t_dict
    for [l:uri, l:edits] in items(a:edit.changes)
      call add(l:groups, [l:uri, l:edits])
    endfor
  elseif has_key(a:edit, 'documentChanges') && type(a:edit.documentChanges) == v:t_list
    for l:ch in a:edit.documentChanges
      if type(l:ch) == v:t_dict && has_key(l:ch, 'textDocument') && has_key(l:ch, 'edits')
        call add(l:groups, [l:ch.textDocument.uri, l:ch.edits])
      endif
    endfor
  endif
  call filter(l:groups, '!empty(v:val[1])')
  let l:keep = cavim#lsp#edit_stays_unsaved(
        \ map(copy(l:groups), 'cavim#lsp#fname_from_uri(v:val[0])'))
  let l:cur = bufnr('%')

  " ---- preflight: nothing changes unless every file passes --------------------
  let l:blocked = []
  let l:dirty = []
  let l:closed = []
  for [l:uri, l:edits] in l:groups
    let l:fname = fnamemodify(cavim#lsp#fname_from_uri(l:uri), ':p')
    let l:bnr = cavim#lsp#file_bufnr(l:fname)
    if !a:0 || index(['format', 'confirmed-directives'], a:1) < 0
      let l:reason = cavim#preproc#blocked(l:uri, l:edits)
      if !empty(l:reason)
        call add(l:blocked, [l:fname, l:reason])
        continue
      endif
    endif
    let l:loaded = l:bnr >= 0 && bufloaded(l:bnr)
    " (Not listed: loaded by :CvConnect or the server's client, not by the user.)
    if !l:loaded || !buflisted(l:bnr)
      call add(l:closed, l:fname)
    endif
    " All files of an edit are written, by us or later by :wall, or none is.
    if len(l:groups) > 1 && ((filereadable(l:fname) && !filewritable(l:fname))
          \ || (l:loaded && getbufvar(l:bnr, '&readonly')))
      call add(l:blocked, [l:fname, 'read-only'])
      continue
    endif
    if l:bnr == l:cur
      continue
    endif
    if l:loaded && !getbufvar(l:bnr, '&modifiable')
      call add(l:blocked, [l:fname, 'buffer is not modifiable'])
    elseif !filereadable(l:fname) && !(l:keep && l:loaded)
      call add(l:blocked, [l:fname, 'file not found'])
    elseif l:keep
      " Not written by us: the change stays in the buffer for the user.
    elseif !filewritable(l:fname) || (l:loaded && getbufvar(l:bnr, '&readonly'))
      call add(l:blocked, [l:fname, 'read-only'])
    elseif l:loaded && getbufvar(l:bnr, '&modified')
      call add(l:dirty, l:fname)
    elseif l:loaded && cavim#lsp#file_lines(l:fname) !=# getbufline(l:bnr, 1, '$')
      call add(l:blocked, [l:fname, 'changed on disk since it was loaded (:checktime to reload)'])
    endif
  endfor
  if !empty(l:blocked)
    let l:report.aborted = 'blocked'
    call cavim#ui#error('Edit not applied, no file was changed:'
          \ . join(map(copy(l:blocked), '"\n  " . s:short(v:val[0]) . ": " . v:val[1]'), ''))
    return -1
  endif
  let l:report.aborted = s:edit_refused(l:groups)
  if !empty(l:report.aborted)
    call cavim#ui#warn('Edit cancelled, no file was changed')
    return -1
  endif
  if !empty(l:dirty) && !cavim#ui#confirm('These files have unsaved changes:'
        \ . join(map(copy(l:dirty), '"\n  " . s:short(v:val)'), '')
        \ . "\n\nApply the edit and save them, including your changes?",
        \ "&Apply and save\n&Cancel", 2)
    let l:report.aborted = 'cancelled'
    call cavim#ui#warn('Edit cancelled, no file was changed')
    return -1
  endif
  let l:elsewhere = s:open_elsewhere(l:closed)
  if !empty(l:elsewhere) && !cavim#ui#confirm('Another running Vim has these files open; no file is changed yet:'
        \ . join(map(l:elsewhere, '"\n  " . s:short(v:val[0]) . ": " . v:val[1]'), '')
        \ . "\n\nBetter save or close them there first. Apply the edit all the same?",
        \ "&Apply\n&Cancel", 2, 1)
    let l:report.aborted = 'cancelled'
    call cavim#ui#warn('Edit cancelled, no file was changed')
    return -1
  endif

  " ---- apply, then write the background files ---------------------------------
  let l:touched = 0
  for [l:uri, l:edits] in l:groups
    let l:fname = fnamemodify(cavim#lsp#fname_from_uri(l:uri), ':p')
    let l:bnr = cavim#lsp#file_bufnr(l:fname)
    if l:bnr < 0
      let l:bnr = bufadd(l:fname)
    endif
    if !bufloaded(l:bnr)
      " silent!: a swap file (of a Vim that crashed, or one the user agreed to)
      " is error E325, which would end the edit here, half of it written.
      silent! call bufload(l:bnr)
    endif
    if l:bnr != l:cur
      " Vim ends an undo step in the current buffer only: two edits made from
      " here would be undone as one there.  Setting the option ends it.
      " -123456: no value of its own, as before.
      let l:levels = getbufvar(l:bnr, '&undolevels')
      call setbufvar(l:bnr, '&undolevels', l:levels == &g:undolevels ? -123456 : l:levels)
    endif
    call cavim#lsp#apply_text_edits_buf(l:bnr, l:edits, a:0 && a:1 ==# 'format')
    call cavim#lsp#sync_buffer(l:bnr)
    let l:touched += 1
    if l:bnr == l:cur
      continue
    endif
    if !buflisted(l:bnr)
      call setbufvar(l:bnr, '&buflisted', 1)
    endif
    if l:keep
      if getbufvar(l:bnr, '&modified')
        call add(l:report.unsaved, l:fname)
      endif
      continue
    endif
    let l:err = s:write_buffer(l:bnr)
    if empty(l:err)
      call add(l:report.saved, l:fname)
    else
      call add(l:report.failed, [l:fname, l:err])
    endif
  endfor

  if !empty(l:report.failed)
    call cavim#ui#error('Edit applied, but these files could not be saved:'
          \ . join(map(copy(l:report.failed), '"\n  " . s:short(v:val[0]) . ": " . v:val[1]'), '')
          \ . (empty(l:report.saved) ? '' : "\nSaved: " . join(map(copy(l:report.saved), 's:short(v:val)'), ', '))
          \ . "\nThe failed files keep the change in their buffers (:ls +).")
  elseif !empty(l:report.unsaved) && !(a:0 > 1 && a:2)
    call cavim#ui#notify('Changed, not saved (open in a window;'
          \ . ' :wall saves them together): '
          \ . join(map(copy(l:report.unsaved), 's:short(v:val)'), ', '))
  endif
  return l:touched
endfunction

" What the last edit changed in other files and left unsaved, between before and
" behind; '' for nothing.
function! cavim#lsp#unsaved_note(before, behind) abort
  let l:n = empty(g:cavim_last_apply.failed) ? len(g:cavim_last_apply.unsaved) : 0
  return l:n ? printf('%s%d other file%s not saved, :wall%s', a:before, l:n, l:n == 1 ? '' : 's', a:behind) : ''
endfunction

" Syntax errors an edit ([[uri, edits], ...]) would add, as the server finds them
" by parsing the files as they would be, only these.  A list, or the reason (a
" text) when they were not checked: that is not the same as no errors.
function! cavim#lsp#edit_errors(groups, ...) abort
  if !cavim#lsp#has_command('checkEdit')
    return empty(cavim#lsp#server()) ? 'no language server is running' : 'this language server cannot check edits'
  endif
  let l:changes = {}
  for [l:uri, l:edits] in a:groups
    let l:changes[l:uri] = get(l:changes, l:uri, []) + l:edits
  endfor
  let l:args = []
  for [l:uri, l:edits] in items(l:changes)
    let l:args += [l:uri, json_encode(l:edits)]
  endfor
  let l:r = cavim#lsp#execute('lazyverilog.checkEdit', l:args, a:0 ? {'timeout': a:1} : {})
  if !l:r.ok
    return empty(l:r.error) ? 'the request failed' : l:r.error
  elseif type(l:r.result) != v:t_dict || type(get(l:r.result, 'errors')) != v:t_list
    return 'the server gave no answer'
  elseif empty(l:r.result.errors) && get(l:r.result, 'files', len(l:changes)) < len(l:changes)
    return printf('the server could read only %d of %d files', l:r.result.files, len(l:changes))
  endif
  return l:r.result.errors
endfunction

" Before anything is written: '' to go on, or why not, when the edit would add
" syntax errors ('syntax') or could not be checked ('unchecked') and the user then
" keeps the files as they are.
function! s:edit_refused(groups) abort
  let l:errors = cavim#lsp#edit_errors(a:groups)
  if type(l:errors) == v:t_string
    return cavim#ui#confirm('This edit was not checked for syntax errors (' . l:errors . '); no file is changed yet.'
          \ . "\n\nApply it all the same?", "&Apply\n&Cancel", 2, 1) ? '' : 'unchecked'
  elseif empty(l:errors)
    return ''
  endif
  let l:shown = map(l:errors[:4], '"\n  " . s:short(cavim#lsp#fname_from_uri(v:val.uri)) . ":" . v:val.line'
        \ . ' . ": " . v:val.message . "\n    " . v:val.text')
  return cavim#ui#confirm('This edit would add ' . (len(l:errors) == 1 ? 'a syntax error' : len(l:errors) . ' syntax errors')
        \ . '; no file is changed yet:' . join(l:shown, '')
        \ . (len(l:errors) > 5 ? "\n  ... and " . (len(l:errors) - 5) . ' more' : '')
        \ . "\n\nApply it all the same?", "&Apply\n&Cancel", 2, 1) ? '' : 'syntax'
endfunction

" [[file, who], ...]: which of the files fnames another running Vim has open, by
" its swap file.  Each directory is read once, however many files are in it.
function! s:open_elsewhere(fnames) abort
  let l:read = {}
  return filter(map(copy(a:fnames), '[v:val, s:swap_user(v:val, l:read)]'), '!empty(v:val[1])')
endfunction

" Who else has file fname open, or ''.  read: {directory: the swap files in it}.
function! s:swap_user(fname, read) abort
  " Vim names the swap file after the file a link leads to.
  let l:file = resolve(a:fname)
  for l:entry in uniq(sort(['.'] + map(split(&directory, '\\\@<!,'), 'substitute(v:val, ''\\\([ ,]\)'', ''\1'', "g")')))
    let l:beside = l:entry =~# '^\.\%(/\|$\)'
    let l:dir = l:beside ? fnamemodify(l:file, ':h') . l:entry[1:] : fnamemodify(l:entry, ':p')
    let l:dir = substitute(l:dir, '/\+$', '', '') . '/'
    if !has_key(a:read, l:dir)
      let a:read[l:dir] = []
      silent! let a:read[l:dir] = !isdirectory(l:dir) ? [] : readdir(l:dir, 'v:val =~# "\\.s[a-w][a-z]$"')
    endif
    " 'dir//': named after the whole path, '/' as '%'.
    let l:whole = l:entry =~# '//$'
    let l:base = l:whole ? tr(l:file, '/', '%') : (l:entry ==# '.' ? '.' : '') . fnamemodify(l:file, ':t')
    for l:name in filter(copy(a:read[l:dir]), 'v:val[: -5] ==# l:base')
      let l:who = s:swap_owner(l:dir . l:name, l:whole || l:beside ? '' : l:file)
      if !empty(l:who)
        return l:who
      endif
    endfor
  endfor
  return ''
endfunction

" Who has the file of the swap file swap open: a text, or '' for this Vim, one that
" is gone, or a swap file of another file than file (when that is given).
function! s:swap_owner(swap, file) abort
  let l:info = swapinfo(a:swap)
  if has_key(l:info, 'error')
    " Of another user, who keeps it closed: nothing tells that it is old.
    return !empty(a:file) || filereadable(a:swap) ? '' : 'its swap file cannot be read'
  elseif !empty(a:file) && resolve(fnamemodify(l:info.fname, ':p')) !=# a:file
    return ''
  endif
  " (A swap file has the first 39 bytes of the host name.)  /proc also has the
  " processes of other users, unless it is told to hide them.
  let l:here = l:info.host ==# strpart(hostname(), 0, 39)
  if l:here && (l:info.pid == getpid() || (isdirectory('/proc/1') && !isdirectory('/proc/' . l:info.pid)))
    return ''
  endif
  return printf('%sprocess %d of %s%s', l:info.dirty ? 'unsaved changes, ' : '', l:info.pid, l:info.user,
        \ l:here ? '' : ' on ' . l:info.host)
endfunction

" 1 when a workspace edit to files a:fnames leaves every change unsaved in
" its buffer: autowrite_workspace_edits is off, or one of the files is the
" current buffer or shown in a window (an edit is saved whole or not at all).
function! cavim#lsp#edit_stays_unsaved(fnames) abort
  if !cavim#config().autowrite_workspace_edits
    return 1
  endif
  for l:fname in a:fnames
    let l:bnr = cavim#lsp#file_bufnr(fnamemodify(l:fname, ':p'))
    if l:bnr > 0 && (l:bnr == bufnr('%') || (bufloaded(l:bnr) && !empty(win_findbuf(l:bnr))))
      return 1
    endif
  endfor
  return 0
endfunction

function! s:short(fname) abort
  return fnamemodify(a:fname, ':~:.')
endfunction

let s:autowriting = 0

" Public: write buffer a:bnr (EDA pre-run save).  '' or the reason.
function! cavim#lsp#write_buffer(bnr) abort
  return s:write_buffer(a:bnr)
endfunction

" Write buffer a:bnr from the current window and come back.  Returns '' or
" the reason it failed.  :write! because the preflight has already checked
" read-only and on-disk changes (a touched but unchanged file must not stop
" on Vim's "changed since reading" question).  When it fails with the file half
" written (a full disk, and no backup: 'nowritebackup', 'backupskip' has /tmp, or
" no room for one), the file gets its old text back.
function! s:write_buffer(bnr) abort
  let l:cur = bufnr('%')
  let l:view = winsaveview()
  let l:hidden = &hidden
  let l:err = ''
  let l:file = fnamemodify(bufname(a:bnr), ':p')
  let l:old = filereadable(l:file) ? readblob(l:file) : v:null
  set hidden
  let s:autowriting = 1
  try
    execute 'silent noautocmd keepalt keepjumps buffer' a:bnr
    silent keepalt write!
  catch
    let l:err = substitute(v:exception, '\C^Vim\%((\a\+)\)\=:', '', '')
  finally
    let s:autowriting = 0
    if bufnr('%') != l:cur
      execute 'silent noautocmd keepalt keepjumps buffer' l:cur
    endif
    call winrestview(l:view)
    let &hidden = l:hidden
  endtry
  if empty(l:err) && getbufvar(a:bnr, '&modified')
    let l:err = 'write did not complete'
  endif
  if !empty(l:err) && getbufvar(a:bnr, '&modified') && type(l:old) == v:t_blob
    try
      if readblob(l:file) !=# l:old
        call writefile(l:old, l:file)
      endif
    catch
      let l:err .= '; THE FILE ON DISK IS NOT COMPLETE: ' . substitute(v:exception, '\C^Vim\%((\a\+)\)\=:', '', '')
    endtry
  endif
  return l:err
endfunction

" ---------------------------------------------------------------------------
" Buffer sync / save hooks
" ---------------------------------------------------------------------------

" Make sure the server has parsed buffer bnr as it is now (REVIEW item 27b):
" send pending changes and wait (up to timeout ms) for the diagnostics of the
" version it was sent last, which it publishes after parsing.  Nothing to wait
" for when that was long ago: 'changedtick' does not tell, ":write" counts in
" it.  Returns 0 on timeout.
function! cavim#lsp#wait_parsed(bnr, ...) abort
  let l:timeout = a:0 ? a:1 : 3000
  call cavim#lsp#sync_buffer(a:bnr)
  let l:start = reltime()
  while !cavim#lsp#parsed(a:bnr)
    if reltimefloat(reltime(l:start)) * 1000 >= l:timeout
      return 0
    endif
    if s:given_up(l:start)
      throw 'cavim: given up'
    endif
    sleep 1m
  endwhile
  return 1
endfunction

" Whether the server has parsed buffer bnr as it is now, and Vim got its
" diagnostics for that.
function! cavim#lsp#parsed(bnr) abort
  let l:srv = cavim#lsp#server()
  return !has_key(get(l:srv, 'changedBuffers', {}), a:bnr) && getbufvar(a:bnr, 'LspDiagsVersion', -1)
        \ >= get(get(get(l:srv, 'syncedBuffers', {}), a:bnr, {}), 'version', 0)
endfunction

" Wait before asking the server again, for the a:nr'th time (from 0): it is
" usually ready in a moment, so not long at first; at most a:max ms.
function! cavim#lsp#pause(nr, max) abort
  execute 'sleep' min([a:max, 5 * float2nr(pow(2, min([a:nr, 10])))]) . 'm'
endfunction

" Tell yegappan/lsp that a buffer changed outside its own editing handlers
" (we modified it with setbufline after applying a workspace edit).
function! cavim#lsp#sync_buffer(bnr) abort
  let l:srv = cavim#lsp#server()
  if empty(l:srv) || !bufexists(a:bnr) || !bufloaded(a:bnr)
    return
  endif
  let l:fn = cavim#lsp#functions()
  if has_key(l:fn, 'textdocDidChange')
    try
      " Pending changes first; then nothing is left to send, unless the
      " listener missed something.
      call listener_flush(a:bnr)
      call l:fn.textdocDidChange(a:bnr)
    catch
    endtry
  endif
endfunction

" textDocument/willSaveWaitUntil: the server formats on save (and runs AutoArg
" on save) only when the project's cavim.toml asks for it.  yegappan/lsp
" does not send this request, so we send it ourselves from BufWritePre.
let s:save_left = 3000
let s:save_notice = 0

" Said once, after the last file of a :wall; the next save waits again.
function! s:save_late() abort
  if !s:save_notice
    let s:save_notice = timer_start(0, function('s:save_told'))
  endif
endfunction

function! s:save_told(timer) abort
  let s:save_notice = 0
  let s:save_left = 3000
  call cavim#ui#notify('the server did not answer: saved without format or AutoArg on save', 'WarningMsg')
endfunction

function! s:save_unchecked(errors, timer) abort
  let s:save_left = 3000
  call cavim#ui#notify('Saved as it is: the edit on save could not be checked (' . a:errors . ')', 'WarningMsg')
endfunction

function! cavim#lsp#will_save() abort
  " Background writes of a workspace edit are not the user saving the file.
  if s:autowriting || &buftype !=# '' || expand('%') ==# ''
    return
  endif
  let l:ft = &filetype
  if index(cavim#config().filetypes, l:ft) < 0
    return
  endif
  if empty(cavim#lsp#server())
    return
  endif
  " The file is written whatever the server does: not after half a minute, and
  " also when the user presses CTRL-C, which would end the :write. The files of
  " one :wall share those three seconds of waiting for nothing; one that gets its
  " answer, however many there are, takes none of them.  The timers above start
  " the next save afresh, so not between two files of a :wall, however long
  " a slow disk takes to write one.
  if s:save_left <= 0
    return s:save_late()
  endif
  let l:left = s:save_left
  let l:start = reltime()
  try
    let l:reply = cavim#lsp#rpc('textDocument/willSaveWaitUntil',
          \ {'textDocument': {'uri': cavim#lsp#buffer_uri()}, 'reason': 1},
          \ {'handleError': 0, 'timeout': s:save_left})
  catch /^Vim:Interrupt$/
    let l:reply = {'timeout': 1}
  endtry
  let l:left -= float2nr(reltimefloat(reltime(l:start)) * 1000)
  let s:save_left = has_key(l:reply, 'timeout') ? 0 : 3000
  if has_key(l:reply, 'timeout')
    call s:save_late()
  elseif has_key(l:reply, 'error')
    call cavim#ui#warn('Saved without formatting or AutoArg: ' . get(l:reply.error, 'message', 'request failed'))
  endif
  if !has_key(l:reply, 'result') || type(l:reply.result) != v:t_list
    return
  endif
  let l:edits = l:reply.result
  if empty(l:edits)
    return
  endif
  " A save asks nothing, so an edit that would take `ifdef lines away is refused.
  let l:dropped = search('\C^\s*`\%(if\|els\|endif\)', 'cnw') > 0
        \ ? cavim#codeaction#dropped_directives({'changes': {cavim#lsp#buffer_uri(): l:edits}}) : []
  if !empty(l:dropped)
    call timer_start(0, {-> cavim#ui#notify(printf('Saved as it is: the edit on save would delete %d `ifdef/`endif line(s)',
          \ len(l:dropped)), 'WarningMsg')})
    return
  endif
  " In what is left of the three seconds.
  try
    let l:errors = cavim#lsp#edit_errors([[cavim#lsp#buffer_uri(), l:edits]], max([l:left, 1]))
  catch /^Vim:Interrupt$/
    let l:errors = 'stopped'
  endtry
  if type(l:errors) == v:t_string
    let s:save_left = l:errors =~# 'timed out\|^stopped$' ? 0 : 3000
    call timer_start(0, function('s:save_unchecked', [l:errors]))
    return
  elseif !empty(l:errors)
    call timer_start(0, {-> cavim#ui#notify(printf('Saved as it is: the edit on save would add a syntax error (line %d: %s)',
          \ l:errors[0].line, l:errors[0].message), 'WarningMsg')})
    return
  endif
  call cavim#lsp#apply_text_edits_buf(bufnr('%'), l:edits, 1)
  call cavim#lsp#sync_buffer(bufnr('%'))
endfunction

" Tell the server that a cavim.toml was saved.
function! cavim#lsp#config_changed(path) abort
  if empty(cavim#lsp#server())
    return
  endif
  call cavim#lsp#notify('workspace/didChangeConfiguration', {
        \ 'settings': {
        \   'lazyverilog': {
        \     'configFile': a:path,
        \     'reason': fnamemodify(a:path, ':t') . ' saved',
        \   },
        \ },
        \ })
endfunction

" The server has more diagnostics of a file than the client shows (its option
" maxDiagnostics): how many, for cavim#ui#status_diag().
function! cavim#lsp#on_left_out(lspserver, reply) abort
  let l:bnr = cavim#lsp#file_bufnr(cavim#lsp#fname_from_uri(get(a:reply.params, 'uri', '')))
  if l:bnr > 0
    call setbufvar(l:bnr, 'cavim_diag_left_out', get(a:reply.params, 'count', 0))
  endif
endfunction

" The server puts all that is wrong in a cavim.toml into one diagnostic on line
" 1, the lines in its text: one for each of them, where it is.
let s:config_errors = '^\%(cavim\|lazyverilog\)\.toml value error(s):\n'

function! cavim#lsp#config_diagnostics(diags) abort
  let l:head = len(a:diags) == 1 ? matchstr(get(a:diags[0], 'message', ''), s:config_errors) : ''
  if empty(l:head)
    return a:diags
  endif
  let [l:out, l:rest] = [[], []]
  for l:line in split(a:diags[0].message[len(l:head) :], "\n")
    let l:lnum = str2nr(matchstr(l:line, '(line \zs\d\+\ze)$'))
    if !l:lnum
      call add(l:rest, l:line)
      continue
    endif
    let l:text = substitute(trim(l:line), ' (line \d\+)$', '', '')
    " Marked as far as the key, or the [section], is long.
    let l:name = matchstr(l:text, '\C^\[[^]]*\]\ze: unknown section\|^\%(\[[^]]*\]\.\)\=\zs[^:]*\ze: ')
    call add(l:out, extend(deepcopy(a:diags[0]), {'message': l:text, 'range': {
          \ 'start': {'line': l:lnum - 1, 'character': 0}, 'end': {'line': l:lnum - 1, 'character': max([1, strchars(l:name)])}}}))
  endfor
  if !empty(l:rest)
    call insert(l:out, extend(copy(a:diags[0]), {'message': l:head . join(l:rest, "\n")}))
  endif
  return l:out
endfunction

" window/showMessage, once Vim is idle: it can arrive while a file is being
" written, whose own message would cover it (patch lsp/0019).  In :messages too.
function! cavim#lsp#on_show_message(lspserver, reply) abort
  let l:type = get(a:reply.params, 'type', 4)
  if l:type < 4
    call timer_start(0, function('s:show_message', [get(a:reply.params, 'message', ''),
          \ get(['None', 'ErrorMsg', 'WarningMsg'], l:type, 'None')]))
  endif
endfunction

function! s:show_message(msg, hl, timer) abort
  let g:cavim_last_notify = a:msg
  redraw
  " "errors:\n  one": together on the line; more of them are lines.
  let l:lines = split(a:msg, "\n")
  if len(l:lines) < 3
    call cavim#ui#result(join(map(l:lines, 'trim(v:val)')), a:hl)
  else
    call cavim#ui#echo(a:msg, a:hl)
  endif
endfunction

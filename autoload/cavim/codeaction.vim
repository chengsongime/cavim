" Code actions, AutoWire, AutoFF — port of the Neovim plugin's code-action
" handling.  Standard edits (AutoInst, AutoArg, AutoFunc, quick fixes,
" snippets) are WorkspaceEdits returned by textDocument/codeAction; AutoWire,
" AutoFF and AutoFF All are server commands whose previews need confirmation.

if exists('g:autoloaded_cavim_codeaction')
  finish
endif
let g:autoloaded_cavim_codeaction = 1

function! cavim#codeaction#command(range, line1, line2) abort
  if a:range <= 0
    call cavim#codeaction#open(a:line1, a:line1)
  else
    call cavim#codeaction#open(a:line1, a:line2)
  endif
endfunction

" ---------------------------------------------------------------------------
" Code action picker
" ---------------------------------------------------------------------------

function! s:diagnostics_for_range(bnr, l1, l2) abort
  let l:out = []
  if !exists('*lsp#diag#GetDiagsForBuf')
    return l:out
  endif
  try
    let l:all = lsp#diag#GetDiagsForBuf(a:bnr)
  catch
    return l:out
  endtry
  let l:Encode = cavim#lsp#functions().encodeRange
  for l:d in l:all
    if type(l:d) != v:t_dict || !has_key(l:d, 'range')
      continue
    endif
    let l:sl = get(l:d.range.start, 'line', -1)
    let l:el = get(l:d.range.end, 'line', -1)
    if l:sl <= a:l2 - 1 && l:el >= a:l1 - 1
      " The client keeps them with character columns.
      call l:Encode(a:bnr, l:d.range)
      call add(l:out, l:d)
    endif
  endfor
  return l:out
endfunction

" The menu line for a code action; one the server marked unavailable
" (`disabled`) carries its reason.
function! cavim#codeaction#menu_title(action) abort
  let l:title = get(a:action, 'title', '(untitled)')
  let l:disabled = get(a:action, 'disabled', {})
  if type(l:disabled) == v:t_dict && has_key(l:disabled, 'reason')
    let l:title .= '  (unavailable: ' . l:disabled.reason . ')'
  endif
  return l:title
endfunction

" The diagnostics that wait_parsed() waits for have no version: those for the text
" before pass for the ones of this one.  For a text it has not parsed the server offers
" a block with clk and rst_n, whatever the module has.  A rename is prepared behind the
" parse, for which that request waits up to 10 s.  Asked for behind the last line: of a
" name that is not declared it says that it cannot be renamed.
function! s:text_read(params) abort
  let l:start = reltime()
  call cavim#ui#with_progress('CodeAction: the server is reading the text...',
        \ {-> cavim#lsp#rpc('textDocument/prepareRename', {'textDocument': a:params.textDocument,
        \ 'position': {'line': line('$'), 'character': 0}}, {'handleError': 0, 'timeout': 12000})})
  return reltimefloat(reltime(l:start)) < 9.9
endfunction

function! cavim#codeaction#open(l1, l2) abort
  let l:bnr = bufnr('%')
  let l:uri = cavim#lsp#buffer_uri(l:bnr)
  let l:line2 = get(getbufline(l:bnr, a:l2), 0, '')
  " AutoFunc wants the name under the cursor; a range starts at its first line.
  let l:start = a:l1 == a:l2 && a:l1 == line('.')
        \ ? cavim#lsp#byte_to_col(l:line2, min([col('.') - 1, strlen(l:line2)])) : 0
  let l:params = {
        \ 'textDocument': {'uri': l:uri},
        \ 'range': {
        \   'start': {'line': a:l1 - 1, 'character': l:start},
        \   'end': {'line': a:l2 - 1,
        \           'character': cavim#lsp#byte_to_col(l:line2, strlen(l:line2))},
        \ },
        \ 'context': {
        \   'diagnostics': s:diagnostics_for_range(l:bnr, a:l1, a:l2),
        \ },
        \ }
  " Ask the server about the text as it is now, not an older parse; if that
  " wait timed out and nothing came back, ask once more.
  let l:parsed = cavim#lsp#wait_parsed(l:bnr)
  if !s:text_read(l:params)
    call cavim#ui#error('CodeAction: try again in a moment, the server is still reading the text just typed')
    return
  endif
  let l:reply = cavim#lsp#rpc('textDocument/codeAction', l:params, {'handleError': 0})
  if !l:parsed && !has_key(l:reply, 'error') && empty(get(l:reply, 'result', []))
    sleep 300m
    let l:reply = cavim#lsp#rpc('textDocument/codeAction', l:params, {'handleError': 0})
  endif
  if has_key(l:reply, 'error')
    call cavim#ui#error('CodeAction: ' . get(l:reply.error, 'message', 'request failed'))
    return
  endif
  let l:actions = get(l:reply, 'result', [])
  if type(l:actions) != v:t_list || empty(l:actions)
    call cavim#ui#echo('CodeAction: no actions available', 'None')
    return
  endif
  call cavim#autoff#offer(l:actions, l:uri, a:l1 - 1)
  let l:titles = []
  for l:a in l:actions
    call add(l:titles, cavim#codeaction#menu_title(l:a))
  endfor
  let l:idx = cavim#ui#select(l:titles, 'Code actions:')
  if l:idx < 0
    return
  endif
  " An action the server marked unavailable here: say why, run nothing.
  let l:disabled = get(l:actions[l:idx], 'disabled', {})
  if type(l:disabled) == v:t_dict && has_key(l:disabled, 'reason')
    call cavim#ui#echo(get(l:actions[l:idx], 'title', 'Code action')
          \ . ': unavailable: ' . l:disabled.reason, 'WarningMsg')
    return
  endif
  let l:title = get(l:actions[l:idx], 'title', '')
  let l:empty = cavim#inst#autoinst_empty(l:title, a:l1)
  if cavim#codeaction#execute(l:actions[l:idx], a:l1, a:l2) && l:empty
    call cavim#inst#autoinst_written(l:title, l:empty)
  endif
endfunction

" Conditional-compilation directive lines.
let s:cond_directive = '\C^\s*`\%(ifn\=def\|elsif\|else\|endif\)\>'

" The directives in lines, without looking at each line here.
function! s:directives(lines) abort
  let l:out = []
  let l:i = match(a:lines, s:cond_directive)
  while l:i >= 0
    call add(l:out, trim(a:lines[l:i]))
    let l:i = match(a:lines, s:cond_directive, l:i + 1)
  endwhile
  return l:out
endfunction

" Without the blanks a formatter changes: `endif//X is `endif  // X.
function! s:tight(line) abort
  return substitute(substitute(a:line, '\s\+', ' ', 'g'), '\W\zs \| \ze\W', '', 'g')
endfunction

" How often each line is there; tight: without those blanks.  lines: a list, or
" what this returned.
function! s:count(lines, tight) abort
  let l:out = {}
  for [l:line, l:n] in type(a:lines) == v:t_dict ? items(a:lines) : map(copy(a:lines), '[v:val, 1]')
    let l:key = a:tight ? s:tight(l:line) : l:line
    let l:out[l:key] = get(l:out, l:key, 0) + l:n
  endfor
  return l:out
endfunction

" Take lines out of kept; those it does not have.
function! s:take(kept, lines, tight) abort
  let l:out = []
  for l:line in a:lines
    let l:key = a:tight ? s:tight(l:line) : l:line
    if get(a:kept, l:key, 0) > 0
      let a:kept[l:key] -= 1
    else
      call add(l:out, l:line)
    endif
  endfor
  return l:out
endfunction

" Directive lines a WorkspaceEdit would remove: [[fname, line text], ...].
" The server parses with the project's defines only, so ports and
" connections under an undefined macro are invisible to it, and AutoInst on
" an instance that has an `ifdef'd connection rewrites the connection list
" without that block.
function! cavim#codeaction#dropped_directives(edit) abort
  let l:groups = []
  if has_key(a:edit, 'changes') && type(a:edit.changes) == v:t_dict
    let l:groups = items(a:edit.changes)
  elseif has_key(a:edit, 'documentChanges') && type(a:edit.documentChanges) == v:t_list
    for l:ch in a:edit.documentChanges
      if type(l:ch) == v:t_dict && has_key(l:ch, 'textDocument') && has_key(l:ch, 'edits')
        call add(l:groups, [l:ch.textDocument.uri, l:ch.edits])
      endif
    endfor
  endif
  let l:out = []
  for [l:uri, l:edits] in l:groups
    if empty(l:edits)
      continue
    endif
    let l:fname = cavim#lsp#fname_from_uri(l:uri)
    let l:bnr = cavim#lsp#file_bufnr(l:fname)
    let l:old = l:bnr >= 0 && bufloaded(l:bnr) ? getbufline(l:bnr, 1, '$')
          \ : cavim#lsp#file_lines(l:fname)
    let l:before = s:directives(l:old)
    if empty(l:before)
      continue
    endif
    let l:kept = s:count(s:directives(cavim#lsp#apply_text_edits_to_lines(l:old, l:edits)), 0)
    let l:gone = s:take(l:kept, l:before, 0)
    if empty(l:gone)
      continue
    endif
    let l:kept = s:count(l:kept, 1)
    let l:gone = s:take(l:kept, l:gone, 1)
    " The code behind a directive (`else x = 1;) may be on a line of its own now.
    for l:line in l:gone
      let l:key = matchstr(l:line, '\C^`\%(else\|endif\|\h\w*\s\+\h\w*\)\>')
      let l:code = strpart(l:line, strlen(l:key)) !~# '^\s*\%(//.*\)\=$'
      let l:key = s:tight(l:key)
      if l:code && get(l:kept, l:key, 0) > 0
        let l:kept[l:key] -= 1
      else
        call add(l:out, [l:fname, l:line])
      endif
    endfor
  endfor
  return l:out
endfunction

" Apply a code action's WorkspaceEdit; if it would delete `ifdef/`endif
" lines, apply only after the user confirms (default: Cancel).
function! s:apply_guarded(edit, title) abort
  let l:dropped = cavim#codeaction#dropped_directives(a:edit)
  if !empty(l:dropped)
    let l:lines = map(l:dropped[: 5], 'v:val[1]')
    let l:msg = a:title . ' would delete ' . len(l:dropped) . ' `ifdef/`endif line(s):'
          \ . "\n  " . join(l:lines, "\n  ") . (len(l:dropped) > 6 ? "\n  ..." : '')
          \ . "\n\nThe server cannot see code under undefined macros. Define them in"
          \ . "\n" . cavim#eda#toml_name() . " ([design] define = [...]) or the filelist (+define+)."
          \ . "\nApply anyway?"
    if !cavim#ui#confirm(l:msg, "&Apply\n&Cancel", 2)
      call cavim#ui#echo(a:title . ': cancelled (keeps the `ifdef blocks)', 'WarningMsg')
      return -1
    endif
  endif
  return cavim#lsp#apply_workspace_edit(a:edit, empty(l:dropped) ? 'action' : 'confirmed-directives')
endfunction

" The server writes a new always block above the cursor's line.  When that is the
" middle of another block or an instance (the cursor on its `end`), behind it.
function! s:out_of_item(edit, lnum) abort
  let l:last = a:lnum > 1 ? cavim#inst#behind_item(a:lnum - 1) : 0
  if l:last < a:lnum
    return a:edit
  endif
  let l:edit = deepcopy(a:edit)
  for l:e in flattennew(values(get(l:edit, 'changes', {}))) + flattennew(map(copy(get(l:edit, 'documentChanges', [])), 'get(v:val, "edits", [])'))
    if l:e.range.start == l:e.range.end && l:e.range.start.line == a:lnum - 1
      let l:e.range = {'start': {'line': l:last, 'character': 0}, 'end': {'line': l:last, 'character': 0}}
    endif
  endfor
  return l:edit
endfunction

" The cursor to the end of the last `begin` that opens the new block: `o` writes its first line.
function! s:into_block(edit) abort
  let l:new = flattennew(values(get(a:edit, 'changes', {}))) + flattennew(map(copy(get(a:edit, 'documentChanges', [])), 'get(v:val, "edits", [])'))
  let l:lnum = empty(l:new) ? 0 : l:new[0].range.start.line + 1
  while l:lnum && getline(l:lnum) !~# '^\s*always_'
    let l:lnum = l:lnum < line('$') ? l:lnum + 1 : 0
  endwhile
  if l:lnum
    call cursor(l:lnum + (getline(l:lnum + 1) =~# '^\s*if\>.*\<begin\s*$'), 1)
    call cursor(0, col('$'))
  endif
endfunction

" Execute one code action (CodeAction or Command object).
function! cavim#codeaction#execute(action, l1, l2) abort
  let l:done = 0
  if has_key(a:action, 'edit') && type(a:action.edit) == v:t_dict
    let l:title = get(a:action, 'title', 'Code action')
    let l:block = l:title =~# '^Insert always_\%(ff\|comb\) block$'
    let l:edit = l:block ? s:out_of_item(a:action.edit, a:l1) : a:action.edit
    let l:done = s:apply_guarded(l:edit, l:title)
    if l:done < 0
      return 0
    endif
    if l:done && l:block
      call s:into_block(l:edit)
    endif
  endif
  if has_key(a:action, 'command') && !empty(a:action.command)
    let l:cmd = a:action.command
    if type(l:cmd) == v:t_string
      let l:cmd = {'title': get(a:action, 'title', ''), 'command': l:cmd}
    endif
    let l:done = s:run_command(l:cmd, a:l1, a:l2) || l:done
    " It said itself why it did nothing, or was cancelled.
    return l:done
  endif
  if !l:done
    call cavim#ui#echo('CodeAction: nothing applied (already up to date?)', 'None')
  endif
  return l:done
endfunction

function! s:run_command(cmd, l1, l2) abort
  let l:name = get(a:cmd, 'command', '')
  let l:args = get(a:cmd, 'arguments', [])
  if index(['lazyverilog.autoffPreview', 'lazyverilog.autoff'], l:name) >= 0
    return cavim#codeaction#autoff_preview(l:args)
  elseif index(['lazyverilog.autoffAllPreview', 'lazyverilog.autoffAll'], l:name) >= 0
    return cavim#codeaction#autoff_all_preview([l:args[0], a:l1 - 1])
  elseif index(['lazyverilog.autowire', 'lazyverilog.autowirepreview'], l:name) >= 0
    let l:uri = len(l:args) > 0 ? l:args[0] : cavim#lsp#buffer_uri()
    let l:line = len(l:args) > 1 ? str2nr(l:args[1]) : line('.') - 1
    return cavim#codeaction#autowire_flow(l:uri, l:line)
  elseif l:name ==# 'editor.action.triggerSuggest'
    call feedkeys("\<C-x>\<C-o>", 'n')
    return 1
  elseif !empty(l:name)
    let l:res = cavim#lsp#execute(l:name, l:args)
    if !l:res.ok
      call cavim#ui#error('CodeAction: ' . l:res.error)
      return 0
    endif
    if type(l:res.result) == v:t_dict && !empty(l:res.result)
      return s:apply_guarded(l:res.result, get(a:cmd, 'title', l:name)) > 0
    endif
    return 1
  endif
  return 0
endfunction

" ---------------------------------------------------------------------------
" AutoWire
" ---------------------------------------------------------------------------

function! cavim#codeaction#autowire() abort
  return cavim#codeaction#autowire_flow(cavim#lsp#buffer_uri(), line('.') - 1)
endfunction

function! cavim#codeaction#autowire_flow(uri, line) abort
  let l:res = cavim#lsp#execute('lazyverilog.autowirepreview', [a:uri, a:line])
  if !l:res.ok
    call cavim#ui#error('AutoWire: ' . l:res.error)
    return 0
  endif
  let l:preview = l:res.result
  if type(l:preview) != v:t_list || empty(l:preview)
    if a:line == line('.') - 1 && empty(cavim#instpath#cursor_module())
      call cavim#ui#warn('AutoWire: the cursor is in no module; put it into the one that lacks declarations')
      return 0
    endif
    call cavim#ui#echo('AutoWire: nothing to add or update', 'None')
    return 0
  endif
  let l:lines = copy(l:preview)
  let l:failed = match(l:preview, '\C^Failed to add:')
  let l:adds = l:failed < 0 ? l:preview : l:failed == 0 ? [] : l:preview[: l:failed - 1]
  call extend(l:lines, cavim#width#autowire(a:uri, l:adds))
  let l:win = cavim#ui#preview('AutoWire Preview', l:lines)
  call cavim#ui#clear_matches(l:win)
  call cavim#ui#match_line(l:win, 1, 'CavimPreviewTitle')
  " Section headers get their own colors, matching the Neovim float.
  let l:groups = {
        \ 'Will add:': 'CavimLintInfo',
        \ 'Will update:': 'CavimLintWarn',
        \ 'Failed to add:': 'CavimLintError',
        \ }
  for l:i in range(len(l:preview))
    let l:t = cavim#ui#trim(l:preview[l:i])
    if has_key(l:groups, l:t)
      call cavim#ui#match_line(l:win, l:i + 1, l:groups[l:t])
    endif
  endfor
  if empty(l:adds)
    " The reasons stay on screen; there is nothing to confirm.
    call cavim#ui#echo('AutoWire: nothing it can add safely, see the preview', 'WarningMsg')
    return 0
  endif
  let l:ok = cavim#ui#confirm('Apply AutoWire changes?')
  call cavim#ui#close_preview()
  if !l:ok
    return 0
  endif
  let l:res2 = cavim#lsp#execute('lazyverilog.autowire', [a:uri, a:line])
  if !l:res2.ok
    call cavim#ui#error('AutoWire: ' . l:res2.error)
    return 0
  endif
  if type(l:res2.result) == v:t_dict && !empty(l:res2.result)
    return cavim#lsp#apply_workspace_edit(l:res2.result) > 0
  endif
  call cavim#ui#echo('AutoWire: no changes', 'None')
  return 0
endfunction

" ---------------------------------------------------------------------------
" AutoFF
" ---------------------------------------------------------------------------

function! cavim#codeaction#autoff_preview_lines(result, title) abort
  let l:lines = [a:title, '']
  let l:pairs = get(a:result, 'pairs', [])
  " Rule 4: the server names the register delay (`<= #DLY`) and the
  " parameter line it adds when the module has none.
  let l:delay = get(a:result, 'delay', '')
  let l:assign = empty(l:delay) ? ' <= ' : ' <= #' . l:delay . ' '
  let l:decl = get(a:result, 'declaration', '')
  if !empty(l:decl)
    call extend(l:lines, ['  Local parameters:', '    ' . substitute(l:decl, '^\s\+', '', ''), ''])
  endif
  let l:has_reset = 0
  let l:has_capture = 0
  for l:p in l:pairs
    if get(l:p, 'missing_if', 0)
      let l:has_reset = 1
    endif
    if get(l:p, 'missing_else', 0)
      let l:has_capture = 1
    endif
  endfor
  if l:has_reset
    call add(l:lines, '  Reset (if) block:')
    for l:p in l:pairs
      if get(l:p, 'missing_if', 0)
        call add(l:lines, printf("    %s%s'0;", get(l:p, 'dst', ''), l:assign))
      endif
    endfor
    call add(l:lines, '')
  endif
  if l:has_capture
    call add(l:lines, '  Capture (else) block:')
    for l:p in l:pairs
      if get(l:p, 'missing_else', 0)
        call add(l:lines, printf('    %s%s%s;', get(l:p, 'dst', ''), l:assign, get(l:p, 'src', '')))
      endif
    endfor
    call add(l:lines, '')
  endif
  return l:lines
endfunction

function! s:autoff_flow(preview_cmd, apply_cmd, preview_args, apply_args, label) abort
  let l:res = cavim#lsp#execute(a:preview_cmd, a:preview_args)
  if !l:res.ok
    call cavim#ui#error(a:label . ': ' . l:res.error)
    return 0
  endif
  let l:result = l:res.result
  if type(l:result) == v:t_dict && has_key(l:result, 'error') && !empty(l:result.error)
    let l:hl = get(l:result, 'warn', 0) ? 'WarningMsg' : 'ErrorMsg'
    call cavim#ui#echo(a:label . ': ' . l:result.error, l:hl)
    return 0
  endif
  if type(l:result) != v:t_dict || empty(get(l:result, 'pairs', []))
    call cavim#ui#echo(a:label . ': nothing to insert', 'None')
    return 0
  endif
  let l:lines = cavim#codeaction#autoff_preview_lines(l:result,
        \ a:label . ': Insert flip-flop assignments?')
  let l:win = cavim#ui#preview('AutoFF Preview', l:lines)
  call cavim#ui#clear_matches(l:win)
  call cavim#ui#match_line(l:win, 1, 'CavimPreviewTitle')
  let l:ok = cavim#ui#confirm('Apply AutoFF changes?')
  call cavim#ui#close_preview()
  if !l:ok
    return 0
  endif
  let l:res2 = cavim#lsp#execute(a:apply_cmd, a:apply_args)
  if !l:res2.ok
    call cavim#ui#error(a:label . ': ' . l:res2.error)
    return 0
  endif
  if type(l:res2.result) == v:t_dict && !empty(l:res2.result)
    return cavim#lsp#apply_workspace_edit(l:res2.result) > 0
  endif
  call cavim#ui#echo(a:label . ': no changes', 'None')
  return 0
endfunction

function! cavim#codeaction#autoff_preview(args) abort
  let l:uri = a:args[0]
  let l:line = len(a:args) > 1 ? str2nr(a:args[1]) : line('.') - 1
  if cavim#autoff#available()
    return cavim#autoff#run(l:uri, l:line, 0)
  endif
  return s:autoff_flow('lazyverilog.autoffPreview', 'lazyverilog.autoffApply',
        \ [l:uri, l:line], [l:uri, l:line], 'AutoFF')
endfunction

function! cavim#codeaction#autoff_all_preview(args) abort
  let l:uri = a:args[0]
  if cavim#autoff#available()
    return cavim#autoff#run(l:uri, get(a:args, 1, line('.') - 1), 1)
  endif
  return s:autoff_flow('lazyverilog.autoffAllPreview', 'lazyverilog.autoffAllApply',
        \ [l:uri], [l:uri], 'AutoFF All')
endfunction

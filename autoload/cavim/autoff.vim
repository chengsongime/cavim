" AutoFF plans use zero-based lines in one parsed module. Old servers keep
" their original preview/apply protocol in codeaction.vim.
function! cavim#autoff#available() abort
  return cavim#lsp#has_command('autoffPlan')
endfunction

function! s:request(args) abort
  let l:res = cavim#lsp#execute('lazyverilog.autoffPlan', a:args)
  if !l:res.ok || type(l:res.result) != v:t_dict
    return {'error': get(l:res, 'error', 'No parsed document'), 'choices': []}
  endif
  return l:res.result
endfunction

" The old menu only knows about a pair written in one declaration.
function! cavim#autoff#offer(actions, uri, line) abort
  if !cavim#autoff#available()
    return
  endif
  let l:index = match(map(copy(a:actions), 'get(v:val, "title", "")'), '\C^AutoFF:')
  if l:index >= 0 && !has_key(a:actions[l:index], 'disabled')
    return
  endif
  let l:plan = s:request([a:uri, a:line, 0])
  if !empty(l:plan.choices)
    let l:entry = {'title': 'AutoFF: insert FF assignments',
          \ 'command': {'command': 'lazyverilog.autoffPreview', 'arguments': [a:uri, a:line]}}
    if l:index >= 0
      let a:actions[l:index] = l:entry
    else
      call add(a:actions, l:entry)
    endif
  endif
endfunction

function! s:reset(choice) abort
  if !a:choice.state
    return "'0"
  endif
  let l:prompt = 'Reset value for ' . a:choice.dst . ': '
  if !empty(a:choice.resets)
    let l:i = cavim#ui#select(a:choice.resets, l:prompt)
    return l:i < 0 ? '' : a:choice.resets[l:i]
  endif
  " Imported enums and explicitly encoded states have no local member list.
  let l:v = trim(cavim#ui#input(l:prompt))
  if l:v =~# '^\%(\h\w*::\)*\h\w*$' || l:v =~# '^''[01]$'
        \ || l:v =~? '^[1-9]\d*''\%(b[01][01_]*\|o[0-7][0-7_]*\|d\d[0-9_]*\|h\x[0-9a-f_]*\)$'
    return l:v
  endif
  if !empty(l:v)
    call cavim#ui#error('AutoFF: enter an enum member or a sized literal')
  endif
  return ''
endfunction

function! s:edits(plan) abort
  let l:groups = {}
  let l:order = []
  for l:c in a:plan.choices
    if !has_key(l:groups, l:c.dst)
      let l:groups[l:c.dst] = []
      call add(l:order, l:c.dst)
    endif
    call add(l:groups[l:c.dst], l:c)
  endfor
  let l:text = {}
  let l:delay = empty(a:plan.delay) ? '' : '#' . a:plan.delay . ' '
  for l:dst in l:order
    let l:options = l:groups[l:dst]
    let l:i = 0
    if len(l:options) > 1
      let l:labels = map(copy(l:options), {_, c -> printf('%s <= %s   L%d  %s',
            \ c.dst, c.src, c.block + 1, trim(getline(c.block + 1)))})
      let l:i = cavim#ui#select(l:labels, 'AutoFF: choose source and always_ff for ' . l:dst)
      if l:i < 0
        return []
      endif
    endif
    let l:c = l:options[l:i]
    if l:c.declaration.line >= 0
      let l:text[l:c.declaration.line] = l:c.declaration.text
    endif
    for l:key in ['reset', 'capture']
      let l:at = l:c[l:key]
      if l:at.line < 0
        continue
      endif
      let l:value = l:key ==# 'reset' ? s:reset(l:c) : l:c.src
      if empty(l:value)
        return []
      endif
      let l:text[l:at.line] = get(l:text, l:at.line, '') . l:at.text
            \ . l:dst . ' <= ' . l:delay . l:value . ";\n"
    endfor
  endfor
  let l:edits = []
  for l:n in sort(keys(l:text), 'n')
    let l:pos = {'line': str2nr(l:n), 'character': 0}
    call add(l:edits, {'range': {'start': l:pos, 'end': l:pos}, 'newText': l:text[l:n]})
  endfor
  return l:edits
endfunction

" What AutoFF looked for, and where a project with other names says so.
function! s:nothing() abort
  let l:own = get(cavim#eda#table(cavim#eda#find_toml(expand('%:p')), 'autoff'), 'register_pattern', '')
  return 'nothing to insert for x/nxt_x, cur_st/nxt_st, ' . (empty(l:own) ? 'x_d/x_q, r_x' : '/' . l:own . '/')
        \ . '; others: [autoff] register_pattern in ' . cavim#eda#toml_name()
endfunction

function! cavim#autoff#run(uri, line, all) abort
  let l:buf = bufnr('%')
  let l:tick = b:changedtick
  if cavim#lsp#buffer_uri() !=# a:uri
    return 0
  endif
  call listener_flush(l:buf)
  let l:args = [a:uri, a:line, a:all]
  let l:plan = s:request(l:args)
  if !empty(l:plan.error) || empty(l:plan.choices)
    call cavim#ui#warn('AutoFF: ' . (empty(l:plan.error) ? s:nothing() : l:plan.error))
    return 0
  endif
  let l:edits = s:edits(l:plan)
  if empty(l:edits)
    return 0
  endif
  let l:lines = ['AutoFF: Insert flip-flop assignments?']
  for l:e in sort(copy(l:edits), {a, b -> a.range.start.line - b.range.start.line})
    let l:n = l:e.range.start.line + 1
    call extend(l:lines, ['', printf('Before L%d: %s', l:n, trim(getline(l:n)))])
    call extend(l:lines, split(l:e.newText, "\n"))
  endfor
  call cavim#ui#preview('AutoFF Preview', l:lines)
  try
    let l:ok = cavim#ui#confirm('Apply AutoFF changes?')
  finally
    call cavim#ui#close_preview()
  endtry
  if !l:ok
    return 0
  endif
  if s:request(l:args) !=# l:plan || bufnr('%') != l:buf || b:changedtick != l:tick
    call cavim#ui#error('AutoFF: source or plan changed, preview again')
    return 0
  endif
  return cavim#lsp#apply_workspace_edit({'changes': {a:uri: l:edits}}) > 0
endfunction

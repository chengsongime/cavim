" :CvLint / :CvLintAll — results in the quickfix list (REVIEW item 19).
"
" Title "Cavim Lint" / "Cavim LintAll", text "[class] message",
" opened at the bottom; the focus stays in the source window.  A new run
" replaces the newest list when it is ours (so :colder still reaches the
" lists before it), otherwise it adds a list.

if exists('g:autoloaded_cavim_lint')
  finish
endif
let g:autoloaded_cavim_lint = 1

" Decode the server's lint result into the plugin's item dicts.
function! cavim#lint#decode(result, filter_file) abort
  let l:items = []
  if type(a:result) != v:t_list
    return l:items
  endif
  let l:sev = {'Error': 'E', 'Warning': 'W', 'Hint': 'I', 'Information': 'I'}
  for l:d in a:result
    if type(l:d) != v:t_dict
      continue
    endif
    if a:filter_file isnot v:null && get(l:d, 'file', '') !=# a:filter_file
      continue
    endif
    let l:msg = get(l:d, 'message', '')
    let l:m = matchlist(l:msg, '^\(\[[^\]]*\]\)\s*\(.*\)$')
    if !empty(l:m)
      let l:class = l:m[1]
      let l:text = l:m[2]
    else
      let l:class = ''
      let l:text = l:msg
    endif
    call add(l:items, {
          \ 'filename': get(l:d, 'file', ''),
          \ 'lnum': get(l:d, 'line', 0),
          \ 'col': get(l:d, 'col', 0),
          \ 'class': l:class,
          \ 'text': l:text,
          \ 'type': get(l:sev, get(l:d, 'severity', 'Warning'), 'W'),
          \ })
  endfor
  call sort(l:items, function('s:cmp_item'))
  return l:items
endfunction

function! s:cmp_item(a, b) abort
  if a:a.filename !=# a:b.filename
    return a:a.filename <# a:b.filename ? -1 : 1
  endif
  if a:a.lnum != a:b.lnum
    return a:a.lnum < a:b.lnum ? -1 : 1
  endif
  if a:a.col != a:b.col
    return a:a.col < a:b.col ? -1 : 1
  endif
  if a:a.text !=# a:b.text
    return a:a.text <# a:b.text ? -1 : 1
  endif
  return 0
endfunction

" Findings as the server's compact answer has them: what a hundred thousand of
" them have in common is said once.
"   files  [path, [kind...], [count...], [[lnum, col, i]...]]
"   kinds  [type, class, text]
" i is a place in the file's own list of kinds.  An older server's answer, and
" items in general, in that form; their order stays.
function! cavim#lint#compact(items) abort
  let l:out = {'files': [], 'kinds': []}
  let [l:known, l:here] = [{}, {}]
  for l:d in a:items
    let l:path = get(l:d, 'filename', '')
    if empty(l:out.files) || l:out.files[-1][0] !=# l:path
      let l:file = [l:path, [], [], []]
      call add(l:out.files, l:file)
      let l:here = {}
    endif
    let l:kind = [get(l:d, 'type', ''), get(l:d, 'class', ''), get(l:d, 'text', '')]
    let l:key = join(l:kind, "\n")
    if !has_key(l:here, l:key)
      if !has_key(l:known, l:key)
        let l:known[l:key] = len(l:out.kinds)
        call add(l:out.kinds, l:kind)
      endif
      let l:here[l:key] = len(l:file[1])
      call add(l:file[1], l:known[l:key])
      call add(l:file[2], 0)
    endif
    let l:i = l:here[l:key]
    let l:file[2][l:i] += 1
    call add(l:file[3], [get(l:d, 'lnum', 0), get(l:d, 'col', 0), l:i])
  endfor
  return l:out
endfunction

" ... and back.
function! cavim#lint#expand(findings) abort
  let l:items = []
  for [l:path, l:here, l:counts, l:rows] in a:findings.files
    let l:kinds = map(copy(l:here), 'a:findings.kinds[v:val]')
    call extend(l:items, map(copy(l:rows), '{"filename": l:path, "lnum": v:val[0], "col": v:val[1],
          \ "class": l:kinds[v:val[2]][1], "text": l:kinds[v:val[2]][2], "type": l:kinds[v:val[2]][0]}'))
  endfor
  return l:items
endfunction

" Put items in the quickfix list titled a:title (see the header).
function! cavim#lint#set_list(title, items, ...) abort
  let l:findings = cavim#lint#compact(a:items)
  return cavim#lint#show(a:title, {'files': l:findings.files,
        \ 'kinds': cavim#lint#qf_kinds(l:findings.kinds)}, a:0 && a:1)
endfunction

" kinds as cavim#qf#set_table() wants them.
function! cavim#lint#qf_kinds(kinds) abort
  return map(copy(a:kinds), '[v:val[0], (empty(v:val[1]) ? "" : v:val[1] . " ") . v:val[2],
        \ matchstr(empty(v:val[1]) ? v:val[2] : v:val[1], "^\\[\\zs[^]]\\+"), []]')
endfunction

" a:shown, kinds of a list made of those of a:found one by one, with the code behind
" the text, 'implicit conversion ... [implicit-conv]': what [lint].nowarn takes.
" Not in the findings themselves, which a baseline compares by text.
function! cavim#lint#add_codes(found, shown) abort
  for [l:k, l:code] in get(a:found, 'codes', [])
    let a:shown[l:k][1] .= ' [' . l:code . ']'
  endfor
  return a:shown
endfunction

" ---- the order to read a list in ----------------------------------------------
" Errors, then what can be a fault of the design (the compiler's warnings: widths,
" signs, connections, and a few rules), then style.  In each part by file and line.
" After a syntax error the compiler misunderstands the rest of the file and can say
" a thousand things of it.  The first one is then the head of the list; the other
" errors of that file go to its end, with the category follow-on.
let s:flood = 20  " a file with more errors than this, one of them of syntax
" The classes of the rules.  5: some of its rules are for faults.
let s:rules = {'[function]': 4, '[module]': 4, '[naming]': 4, '[style]': 4, '[task]': 4, '[instance]': 5, '[statement]': 5}
let s:faults = 'infer a latch\|nonblocking\|missing default\|missing port\|unknown port'

" Of each kind [type, class, text]: 0 an error of syntax (a:syntax has its place),
" 1 the compiler's other errors, 2 a rule whose severity is error, 3 maybe a fault,
" 4 style.
function! cavim#lint#ranks(kinds, syntax) abort
  let l:ranks = map(copy(a:kinds), 'v:val[0] ==# "E" ? (has_key(s:rules, v:val[1]) ? 2 : 1) : get(s:rules, v:val[1], 3)')
  call map(l:ranks, 'v:val < 5 ? v:val : a:kinds[v:key][2] =~# s:faults ? 3 : 4')
  for l:k in a:syntax
    let l:ranks[l:k] = 0
  endfor
  return l:ranks
endfunction

" a:files (see cavim#lint#compact()) in that order, as a table for
" cavim#qf#set_table().  a:kinds is what the list shows of each kind and gets some
" more, a:ranks their ranks.
function! cavim#lint#arrange(files, kinds, ranks) abort
  let l:out = [[], [], [], [], []]  " heads, errors, maybe faults, style, follow-on
  let l:after = {}                  " by kind: the same as follow-on
  for l:file in a:files
    let l:ranks = map(copy(l:file[1]), 'a:ranks[v:val]')
    let l:errors = 0
    if index(l:ranks, 0) >= 0
      for l:k in range(len(l:ranks))
        let l:errors += l:ranks[l:k] < 2 ? l:file[2][l:k] : 0
      endfor
    endif
    if l:errors > s:flood
      let l:rows = filter(copy(l:file[3]), 'l:ranks[v:val[2]] < 2')
      let [l:line, l:col, l:i] = remove(l:rows, indexof(l:rows, 'l:ranks[v:val[2]] == 0'))
      let l:head = copy(a:kinds[l:file[1][l:i]])
      let l:head[1] .= printf(' (+%d errors in this file that can follow from it: end of the list)', l:errors - 1)
      call add(a:kinds, l:head)
      call add(l:out[0], [l:file[0], [len(a:kinds) - 1], [1], [[l:line, l:col, 0]]])
      let l:here = copy(l:file[1])
      for l:k in range(len(l:here))
        if l:ranks[l:k] < 2
          if !has_key(l:after, l:here[l:k])
            let l:after[l:here[l:k]] = len(a:kinds)
            let l:kind = copy(a:kinds[l:here[l:k]])
            let l:kind[2] = 'follow-on'
            call add(a:kinds, l:kind)
          endif
          let l:here[l:k] = l:after[l:here[l:k]]
        endif
      endfor
      let l:counts = map(copy(l:file[2]), 'l:ranks[v:key] < 2 ? v:val : 0')
      let l:counts[l:i] -= 1
      call add(l:out[4], [l:file[0], l:here, l:counts, l:rows])
      let l:first = 2
    else
      let l:first = 0
    endif
    if empty(l:ranks) | continue | endif
    let [l:least, l:most] = [min(l:ranks), max(l:ranks)]
    if l:least > 2 && l:least == l:most
      call add(l:out[l:least - 1], l:file)
      continue
    endif
    for [l:to, l:from, l:till] in (l:least < 3 ? [[1, l:first, 2]] : []) + [[2, 3, 3], [3, 4, 4]]
      let l:part = cavim#qf#part(l:file, map(copy(l:ranks), 'v:val >= l:from && v:val <= l:till'))
      if !empty(l:part)
        " A list of kinds of its own tells the parts of one file apart.
        call add(l:out[l:to], l:part is l:file ? l:part : [l:part[0], copy(l:part[1])] + l:part[2:])
      endif
    endfor
  endfor
  return extend({'files': flattennew(l:out, 1), 'kinds': a:kinds}, empty(l:after) ? {'whole': a:files} : {})
endfunction

" ', 1200 of them can follow from a syntax error (at the end)', or ''.
function! s:follow_on(table) abort
  let l:n = has_key(a:table, 'whole') ? 0 : get(cavim#qf#counts(a:table, 'category'), 'follow-on', 0)
  return l:n ? printf(', %d of them can follow from a syntax error (end of the list)', l:n) : ''
endfunction

" The same with a table for cavim#qf#set_table().  Empty: clear our newest list
" instead of leaving stale results, and close the window.  D1 also activates an
" empty list when switching views (a:activate).
function! cavim#lint#show(title, table, activate) abort
  let l:last = getqflist({'nr': '$', 'title': 0, 'context': 0})
  let l:c = l:last.context
  let l:ours = type(l:c) == v:t_dict && get(l:c, 'cv_source', '') ==# 'Lint'
        \ && l:c.display ==# l:last.title && l:c.base ==# a:title
  let l:empty = empty(a:table.files)
  if l:empty && !l:ours && !a:activate
    return
  endif
  call cavim#qf#set_table(l:ours ? 'r' : ' ', 'Lint', a:title, a:table, l:ours ? l:last.nr : 0)
  if l:ours && (!l:empty || a:activate)
    silent execute l:last.nr . 'chistory'
  endif
  if l:empty
    cclose
    return
  endif
  let l:win = win_getid()
  call cavim#qf#open()
  call win_gotoid(l:win)
endfunction

" Project root of path: nearest lazyverilog.toml, else the checkout, else
" the file's directory.
function! cavim#lint#project_root(path) abort
  let l:dir = fnamemodify(a:path, ':p:h')
  let l:toml = cavim#eda#find_toml(a:path)
  if !empty(l:toml)
    return fnamemodify(l:toml, ':p:h')
  endif
  let l:co = cavim#lsp#checkout_root(a:path)
  return empty(l:co) ? l:dir : l:co
endfunction

" Number of SystemVerilog/Verilog files under root (hidden directories
" skipped), counting stops once it exceeds limit.
function! cavim#lint#count_files(root, limit) abort
  let l:exts = cavim#config().extensions
  let l:n = 0
  let l:dirs = [a:root]
  while !empty(l:dirs) && l:n <= a:limit
    let l:dir = remove(l:dirs, 0)
    for l:e in readdirex(l:dir, {e -> e.name !~# '^\.'})
      if l:e.type ==# 'dir' || (l:e.type ==# 'link' && isdirectory(l:dir . '/' . l:e.name))
        call add(l:dirs, l:dir . '/' . l:e.name)
      elseif index(l:exts, fnamemodify(l:e.name, ':e')) >= 0
        let l:n += 1
        if l:n > a:limit
          break
        endif
      endif
    endfor
  endwhile
  return l:n
endfunction

" Findings of the last :CvLint in the files the buffer includes.
let s:included = 0

" The server's answer as findings: compact, or an older server's list, of which
" a:file (or v:null: all) is kept.  Sets s:included.
function! s:findings(result, file) abort
  if type(a:result) == v:t_dict
    let l:all = a:result
    let l:mine = a:file is v:null ? l:all.files : filter(copy(l:all.files), 'v:val[0] ==# a:file')
    let s:included = a:file is v:null ? 0 : cavim#qf#size(l:all) - cavim#qf#size({'files': l:mine})
    return {'files': l:mine, 'kinds': l:all.kinds, 'notes': get(l:all, 'notes', []),
          \ 'checked': get(l:all, 'checked', -1), 'syntax': get(l:all, 'syntax', []),
          \ 'codes': get(l:all, 'codes', [])}
  endif
  let l:items = cavim#lint#decode(a:result, a:file)
  let s:included = a:file is v:null ? 0 : len(a:result) - len(l:items)
  return cavim#lint#compact(l:items)
endfunction

" The buffer that a lint is about: the current one or, from the quickfix window, a
" tree or a preview, that of the last RTL window.  0 without one.
function! s:source() abort
  for l:win in [winnr(), winnr('#')] + range(1, winnr('$'))
    if index(['verilog', 'systemverilog'], getbufvar(winbufnr(l:win), '&filetype')) >= 0
          \ && empty(getbufvar(winbufnr(l:win), '&buftype'))
      return winbufnr(l:win)
    endif
  endfor
  return 0
endfunction

function! cavim#lint#source() abort
  return s:source()
endfunction

" Run lint.  all=0: current file, server command lazyverilog.lint.
" all=1: whole project, lazyverilog.lintAll; asks first only when the project
" has more files than lint_all_confirm_files (REVIEW item 21).  The findings (see
" cavim#lint#compact()) with
"   notes    what was not checked and why, one text each
"   checked  0: no file at all
"   syntax   the kinds that are errors of syntax
"   codes    [kind, code] of the compiler's warnings
" or v:null.
function! cavim#lint#collect(all, ...) abort
  let l:bnr = s:source()
  if !l:bnr && a:all && empty(&buftype) && filereadable(expand('%:p'))
    " Its lazyverilog.toml, a filelist: the project is that of the directory.
    let l:bnr = bufnr('%')
  endif
  if !l:bnr
    " (The server knows no such file: "no violations found".)
    call cavim#ui#warn(printf('%s: %s is not a Verilog/SystemVerilog buffer; run it from an RTL source window',
          \ !a:all ? 'Lint' : a:0 && a:1 ? 'LintSnapshot' : 'LintAll',
          \ empty(bufname('%')) ? 'this window' : fnamemodify(bufname('%'), ':t')))
    return v:null
  endif
  let l:uri = cavim#lsp#buffer_uri(l:bnr)
  if !a:all && !cavim#lsp#handles_buffer(l:bnr)
    " The server would find nothing wrong in it.
    call cavim#ui#error('Lint: this is not an RTL file, go to the window of one')
    return v:null
  endif
  if a:all
    let l:limit = get(cavim#config(), 'lint_all_confirm_files', 2000)
    if l:limit > 0
      let l:root = cavim#lint#project_root(fnamemodify(bufname(l:bnr), ':p'))
      let l:n = cavim#lint#count_files(l:root, l:limit)
      if l:n > l:limit && !cavim#ui#confirm(printf('LintAll: %s has more than %d source files;'
            \ . ' parsing and linting all of them may take a while. Continue?', l:root, l:limit),
            \ "&Yes\n&No", 2)
        call cavim#ui#echo('LintAll cancelled', 'None')
        return v:null
      endif
    endif
    let l:label = a:0 && a:1 ? 'LintSnapshot' : 'LintAll'
    call cavim#ui#progress(l:label . ': parsing and linting project files...')
    let l:res = cavim#lsp#execute('lazyverilog.' . tolower(l:label[0]) . l:label[1:], [l:uri, 'compact'])
    redraw
    let l:filter = v:null
  else
    " The first one elaborates the whole design: say so when that takes time.
    let l:res = cavim#ui#with_progress('Lint: checking the file in its design...',
          \ {-> cavim#lsp#execute('lazyverilog.lint', [l:uri, 'compact'])})
    let l:label = 'Lint'
    " The server's name of the file, not Vim's, which can change (symbolic links).
    let l:filter = cavim#lsp#fname_from_uri(l:uri)
  endif
  if !l:res.ok
    call cavim#ui#error(l:label . ': ' . l:res.error)
    return v:null
  endif
  if type(l:res.result) != v:t_list && !(type(l:res.result) == v:t_dict && has_key(l:res.result, 'files'))
    let l:msg = type(l:res.result) == v:t_dict ? get(l:res.result, 'error', '') : ''
    call cavim#ui#error(l:label . ': ' . (empty(l:msg) ? 'invalid response, check the server version' : l:msg))
    return v:null
  endif
  return s:findings(l:res.result, l:filter)
endfunction

" 'style 104733, other 4300': the classes of a long list, the largest first.
function! s:classes(table) abort
  let l:counts = cavim#qf#counts(a:table, 'category')
  return len(l:counts) < 2 ? '' : join(map(sort(items(l:counts), {a, b -> b[1] - a[1]}),
        \ 'v:val[0] . " " . v:val[1]'), ', ')
endfunction

" What puts it right goes with a note of the server; on one line it is all of it:
" [note, with the cure, the short one].
let s:cures = [
      \ ['\C\(this file is not in the filelist\)\(.*\)', '\1 (:cvprojectadd adds it)\2', '\1 (:cvprojectadd adds it)'],
      \ ['\C\(no lazyverilog\.toml with a filelist for this file\)\(.*\)', '\1 (:cvprojectnew writes one)\2', 'no lazyverilog.toml, :cvprojectnew writes one'],
      \ ['\C\(\d\+ findings\=\) below a top module .* left out: \(\a\+ \[design\]\.top\)', '&', '\2: \1 left out'],
      \ ]

function! s:cured(notes, short) abort
  let l:out = copy(a:notes)
  for [l:note, l:long, l:short] in s:cures
    call map(l:out, {_, v -> substitute(v, l:note, a:short ? l:short : l:long, '')})
  endfor
  return join(map(l:out, '"; " . v:val'), '')
endfunction

" Findings that only the defaults of parameters make, in modules without an instance:
" nothing to put right.  Complete on the screen once in a session, a number after that.
let s:left_out = '\C^\d\+\ze findings\= left out in modules without an instance'
let s:left_out_told = 0

" How far the check goes by the design and its filelist: said, but the result is no
" worse for it.  What could not be read or was cut short warns.
let s:by_design = '\C^\d\+ findings\= below a top module \| \%(outside of \[design\]\.top\|not reached from a top module\)\>'
      \ . '\|^this file is not in the filelist: checked by itself'

function! s:gaps(found) abort
  return filter(copy(get(a:found, 'notes', [])), 'v:val !~# s:left_out')
endfunction

" a:text (a:short where that is too long for one line), then what a:found left out.
function! cavim#lint#tell(text, short, found) abort
  let l:gaps = s:gaps(a:found)
  let l:n = join(map(copy(get(a:found, 'notes', [])), 'matchstr(v:val, s:left_out)'), '')
  let l:left = empty(l:n) ? '' : '; ' . l:n . ' left out'
  let l:full = a:text . s:cured(l:gaps, 0) . l:left
  if !empty(l:n) && !s:left_out_told
    let l:full .= ', caused only by parameter defaults of unused modules'
    let s:left_out_told = cavim#ui#fits(l:full)
  elseif !empty(l:n)
    let l:full .= ' (:messages)'
  endif
  call cavim#ui#result(l:full, empty(filter(copy(l:gaps), 'v:val !~# s:by_design')) ? 'None' : 'WarningMsg',
        \ a:short . s:cured(l:gaps, 1) . (empty(l:n) ? '' : l:left . ' (:messages)'))
endfunction

function! cavim#lint#run(all) abort
  let l:found = cavim#lint#collect(a:all)
  if l:found is v:null
    return
  endif
  let l:label = a:all ? 'LintAll' : 'Lint'
  let l:table = cavim#lint#arrange(l:found.files, cavim#lint#add_codes(l:found, cavim#lint#qf_kinds(l:found.kinds)),
        \ cavim#lint#ranks(l:found.kinds, get(l:found, 'syntax', [])))
  call cavim#lint#show('Cavim ' . l:label, l:table, 0)
  let l:rest = s:included ? printf(', %d in included files (:CvLintAll)', s:included) : ''
  let l:n = cavim#qf#size(l:found)
  if !l:n
    " No finding says little of what nobody looked at.
    let l:text = l:label . (get(l:found, 'checked', -1) == 0 ? ': nothing was checked'
          \ : !empty(l:rest) ? ': no violations in this file' . l:rest : ': no violations found')
    call cavim#lint#tell(l:text . (!empty(s:gaps(l:found)) && l:text =~# 'found$' ? ' in what was checked' : ''), l:text, l:found)
    return
  endif
  " Nobody reads a thousand of them: say what they are, the errors first, and
  " that a key filters.
  let l:classes = l:n > 1000 ? s:classes(l:table) : ''
  let l:errors = l:n > 1000 ? get(cavim#qf#counts(l:table, 'severity'), 'Error', 0) : 0
  let l:short = printf('%s: %d violation(s)', l:label, l:n)
        \ . (l:errors ? printf(', %d errors (e filters)', l:errors) : '')
  call cavim#lint#tell(l:short . s:follow_on(l:table) . l:rest
        \ . (empty(l:classes) ? '' : '; f filters: ' . l:classes), l:short . l:rest, l:found)
endfunction

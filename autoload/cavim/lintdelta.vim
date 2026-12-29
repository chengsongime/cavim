" Filter a complete project snapshot. Never persist a filtered list.
" Findings are in the form of cavim#lint#compact(): work by file and by kind, and
" by finding only where a file's findings are not the ones they were.
let s:categories = ['functional', 'connection', 'width', 'synthesis', 'style', 'naming']
let s:last = {}

function! cavim#lintdelta#category(item) abort
  let l:c = tolower(a:item.class)
  let l:t = tolower(a:item.text)
  if l:c ==# '[naming]' || l:c =~# 'lint-naming-'
    return 'naming'
  elseif index(['[style]', '[module]'], l:c) >= 0 || l:c =~# 'lint-style-'
    return 'style'
  elseif l:c =~# 'width' || l:t =~# '\<\%(width\|truncat\w*\|extend\w*\|signedness\)\>\|\d\+[- ]bit\>'
    return 'width'
  elseif l:c =~# 'instance\|connect' || l:t =~# 'unconnected\|connected to nothing\|undriven\|multiple drivers\|port connection\|missing port'
    return 'connection'
  elseif l:c =~# 'synth' || l:t =~# 'latch\|synthesiz\|synthesis\|nonblocking\|blocking assignment'
    return 'synthesis'
  elseif l:t =~# 'raw always\|#dly\|begin/end\|call style\|trailing whitespace'
    return 'style'
  endif
  return 'functional'
endfunction

" What a baseline belongs to, hashed.  key: the project, the profile and what the
" design and lint sections of lazyverilog.toml say, not their comments and
" layout.  filelist: its entries; a new design gets files all the time, so a
" baseline of an older filelist is still the one to compare with.
function! s:config(root) abort
  let l:toml = a:root . '/lazyverilog.toml'
  let l:parts = [a:root]
  let l:files = []
  if filereadable(l:toml)
    let l:d = cavim#eda#read_design(l:toml)
    let l:list = type(l:d.vcode) == v:t_string && !empty(l:d.vcode) ? l:d.vcode : ''
    let l:parts += [l:d.profile, l:d.define, l:d.top, l:d.run_dir, l:list]
          \ + filter(cavim#eda#settings(l:toml, '^\%(design\|lint\%(\..*\)\=\)$'),
          \   'v:val[0] !~# ''^design\.\%(vcode\|define\|top\|run_dir\)$''')
    if !empty(l:list)
      let l:files = readfile(s:filelist(a:root, l:list))
    elseif type(l:d.vcode) == v:t_list
      let l:files = l:d.vcode
    endif
    call filter(map(l:files, 'trim(substitute(v:val, ''//.*$\|^\s*#.*$'', "", ""))'), '!empty(v:val)')
  endif
  return {'key': sha256(json_encode(l:parts)), 'filelist': sha256(json_encode(l:files))}
endfunction

function! s:filelist(root, vcode) abort
  let l:f = a:vcode =~# '^/' ? a:vcode : a:root . '/' . a:vcode
  if !filereadable(l:f)
    throw 'Lint: missing filelist ' . l:f
  endif
  return l:f
endfunction

" The key before it left out the comments: the whole text of both files.
function! s:old_key(root) abort
  let l:toml = a:root . '/lazyverilog.toml'
  let l:parts = [a:root]
  if filereadable(l:toml)
    call add(l:parts, readfile(l:toml, 'b'))
    let l:d = cavim#eda#read_design(l:toml)
    if !empty(l:d.profile)
      call add(l:parts, 'profile ' . l:d.profile)
    endif
    let l:f = l:d.vcode
    if type(l:f) == v:t_string && !empty(l:f)
      call add(l:parts, readfile(s:filelist(a:root, l:f), 'b'))
    endif
  endif
  return sha256(json_encode(l:parts))
endfunction

function! s:baseline(root, config) abort
  let l:dir = expand(cavim#config().lint_baseline_dir)
  let l:dirs = [l:dir]
  if empty(l:dir)
    let l:dir = (empty($XDG_DATA_HOME) ? expand('~/.local/share') : $XDG_DATA_HOME)
          \ . '/cavim/lint'
    " The second one: saved before the rename to Cavim.
    let l:dirs = [l:dir, fnamemodify(l:dir, ':h:h') . '/lazyverilog-gvim/lint']
  endif
  let l:new = l:dir . '/' . a:config.key . '.json'
  if !filereadable(l:new)
    " Saved by an older version for just this configuration: start from that one.
    let l:key = s:old_key(a:root)
    let l:keys = a:config.key . '","filelist":"' . a:config.filelist
    for l:old in filter(map(l:dirs, 'v:val . "/" . l:key . ".json"'), 'filereadable(v:val)')[:0]
      call mkdir(l:dir, 'p', 0700)
      call writefile(map(readfile(l:old, 'b'), 'substitute(v:val, l:key, l:keys, "")'), l:new, 'b')
    endfor
  endif
  return l:new
endfunction

" Version 1 has a Dict per finding. It is what an older Cavim reads, and small
" enough as long as the findings are few.
let s:few = 1000

function! s:save(path, config, findings) abort
  let l:dir = fnamemodify(a:path, ':h')
  call mkdir(l:dir, 'p', 0700)
  let l:tmp = a:path . '.' . getpid() . '.tmp'
  let l:data = extend(cavim#qf#size(a:findings) > s:few
        \ ? {'version': 2, 'files': a:findings.files, 'kinds': a:findings.kinds}
        \ : {'version': 1, 'items': cavim#lint#expand(a:findings)}, a:config)
  if writefile([json_encode(l:data)], l:tmp) != 0 || rename(l:tmp, a:path) != 0
    throw 'Lint: cannot save ' . a:path
  endif
endfunction

function! s:is_item(d) abort
  return type(a:d) == v:t_dict && type(get(a:d, 'lnum', '')) == v:t_number
        \ && type(get(a:d, 'col', '')) == v:t_number
        \ && empty(filter(['filename','type','class','text'], 'type(get(a:d, v:val, 0)) != v:t_string'))
endfunction

" [path, [kind...], [count...], [row...]] with a:kinds kinds.  The rows are looked
" at when they are used: there can be 200,000, nearly all as the server has them.
function! s:is_file(f, kinds) abort
  return type(a:f) == v:t_list && map(copy(a:f), 'type(v:val)') == [v:t_string, v:t_list, v:t_list, v:t_list]
        \ && len(a:f[1]) == len(a:f[2])
        \ && indexof(a:f[1] + a:f[2], 'type(v:val) != v:t_number || v:val < 0') < 0
        \ && (empty(a:f[1]) || max(a:f[1]) < a:kinds)
endfunction

function! s:check_rows(file) abort
  let l:n = len(a:file[1])
  if indexof(a:file[3], 'type(v:val) != v:t_list || len(v:val) != 3 || type(v:val[0]) != v:t_number'
        \ . ' || type(v:val[1]) != v:t_number || type(v:val[2]) != v:t_number || v:val[2] < 0 || v:val[2] >= l:n') >= 0
    throw 'Lint: invalid baseline item'
  endif
  return a:file
endfunction

" [findings, whether they are those of an older filelist]
function! s:load(path, config) abort
  if !filereadable(a:path)
    throw 'Lint: no baseline for this project/configuration. Run :CvLintBaseline'
  endif
  let l:b = json_decode(join(readfile(a:path), "\n"))
  let l:version = type(l:b) == v:t_dict && get(l:b, 'key', '') ==# a:config.key ? get(l:b, 'version', 0) : 0
  let l:older = l:version && get(l:b, 'filelist', a:config.filelist) !=# a:config.filelist
  if l:version is 1 && type(get(l:b, 'items', 0)) == v:t_list
    if indexof(l:b.items, {_, d -> !s:is_item(d)}) >= 0
      throw 'Lint: invalid baseline item'
    endif
    return [cavim#lint#compact(l:b.items), l:older]
  elseif l:version is 2 && type(get(l:b, 'files', 0)) == v:t_list && type(get(l:b, 'kinds', 0)) == v:t_list
    let l:kinds = len(l:b.kinds)
    if indexof(l:b.kinds, 'type(v:val) != v:t_list || map(copy(v:val), "type(v:val)") != [v:t_string, v:t_string, v:t_string]') >= 0
          \ || indexof(l:b.files, {_, f -> !s:is_file(f, l:kinds)}) >= 0
      throw 'Lint: invalid baseline item'
    endif
    return [{'files': l:b.files, 'kinds': l:b.kinds}, l:older]
  endif
  throw 'Lint: invalid baseline ' . a:path
endfunction

" a:file with the rows that a:rows has instead of its own.
function! s:with_rows(file, rows) abort
  let l:counts = repeat([0], len(a:file[1]))
  for l:r in a:rows
    let l:counts[l:r[2]] += 1
  endfor
  return [a:file[0], a:file[1], l:counts, a:rows]
endfunction

" More leftovers of one kind than this are paired in order, not by distance.
let s:near = 200

" One file: the kinds (as Lists) and rows it had, and those it has now, both by
" line.  Each finding has at most one of the other side with its text.  Which of
" several is the new one shows in the others: an edit moves all below it by the
" same number of lines, so the distances between them stay, and a diff of the
" findings written as distances finds the ones that were there.
function! s:compare_rows(old_kinds, old_rows, kinds, rows) abort
  let l:number = {}
  for l:kind in a:kinds
    let l:number[json_encode(l:kind)] = len(l:number)
  endfor
  " The old kinds by the numbers of the new ones; -1: gone.
  let l:same = map(copy(a:old_kinds), {_, k -> get(l:number, json_encode(k), -1)})
  let l:kept = {}
  for l:k in l:same
    let l:kept[l:k] = 1
  endfor
  " [line, col, kind, place in the rows] of those that can have a partner.
  let l:old = filter(map(copy(a:old_rows), '[v:val[0], v:val[1], l:same[v:val[2]], v:key]'), 'v:val[2] >= 0')
  let l:new = filter(map(copy(a:rows), '[v:val[0], v:val[1], v:val[2], v:key]'), 'has_key(l:kept, v:val[2])')
  let [l:gone, l:is_new] = [repeat([1], len(a:old_rows)), repeat([1], len(a:rows))]
  let l:Written = {rows -> map(copy(rows), '(v:val[0] - (v:key ? rows[v:key - 1][0] : 0)) . " " . v:val[1] . " " . v:val[2]')}
  let l:hunks = empty(l:old) || empty(l:new)
        \ ? [{'from_idx': 0, 'from_count': len(l:old), 'to_idx': 0, 'to_count': len(l:new)}]
        \ : diff(l:Written(l:old), l:Written(l:new), {'output': 'indices'})
  let l:left = {}  " by kind: [[old row, where it would be now]...], [new row...]
  let [l:i, l:j, l:moved] = [0, 0, 0]
  for l:h in l:hunks + [{'from_idx': len(l:old), 'from_count': 0, 'to_idx': len(l:new), 'to_count': 0}]
    while l:i < l:h.from_idx
      let l:gone[l:old[l:i][3]] = 0
      let l:is_new[l:new[l:j][3]] = 0
      let l:moved = l:new[l:j][0] - l:old[l:i][0]
      let [l:i, l:j] += [1, 1]
    endwhile
    let [l:i, l:j] = [l:h.from_idx + l:h.from_count, l:h.to_idx + l:h.to_count]
    " By as much as those behind moved, or else those before.
    let l:here = {}
    let l:added = l:h.to_count ? l:new[l:h.to_idx : l:j - 1] : []
    for l:n in l:added
      let l:here[l:n[0] . ' ' . l:n[1] . ' ' . l:n[2]] = l:n
    endfor
    let l:behind = l:i < len(l:old) && l:j < len(l:new) ? l:new[l:j][0] - l:old[l:i][0] : l:moved
    let l:rest = l:h.from_count ? l:old[l:h.from_idx : l:i - 1] : []
    for l:by in uniq([l:behind, l:moved])
      let l:missed = []
      for l:o in l:rest
        let l:at = (l:o[0] + l:by) . ' ' . l:o[1] . ' ' . l:o[2]
        if has_key(l:here, l:at)
          let l:gone[l:o[3]] = 0
          let l:is_new[remove(l:here, l:at)[3]] = 0
        else
          call add(l:missed, l:o)
        endif
      endfor
      let l:rest = l:missed
    endfor
    for l:o in l:rest
      let l:of = extend(l:left, {l:o[2]: [[], []]}, 'keep')[l:o[2]]
      call add(l:of[0], [l:o[3], l:o[0] + l:behind])
    endfor
    for l:n in l:added
      if l:is_new[l:n[3]]
        call add(extend(l:left, {l:n[2]: [[], []]}, 'keep')[l:n[2]][1], l:n)
      endif
    endfor
  endfor
  " What is left: the nearest.
  for [l:olds, l:news] in values(l:left)
    let l:far = len(l:olds) > s:near || len(l:news) > s:near
    for [l:o, l:line] in l:olds
      if empty(l:news)
        break
      endif
      let l:distances = l:far ? [0] : map(copy(l:news), 'abs(v:val[0] - l:line)')
      let l:gone[l:o] = 0
      let l:is_new[remove(l:news, index(l:distances, min(l:distances)))[3]] = 0
    endfor
  endfor
  return {'new': filter(copy(a:rows), 'l:is_new[v:key]'), 'existing': filter(copy(a:rows), '!l:is_new[v:key]'),
        \ 'resolved': filter(copy(a:old_rows), 'l:gone[v:key]')}
endfunction

" What a:current has that a:old has not, what both have and what is gone, in the
" order of the files. Findings, or Lists of items.
function! cavim#lintdelta#compare(old, current) abort
  if type(a:current) == v:t_list
    return map(cavim#lintdelta#compare(cavim#lint#compact(a:old), cavim#lint#compact(a:current)),
          \ 'cavim#lint#expand(v:val)')
  endif
  let l:out = {'new': {'files': [], 'kinds': a:current.kinds}, 'existing': {'files': [], 'kinds': a:current.kinds},
        \ 'resolved': {'files': [], 'kinds': a:old.kinds}}
  let l:before = {}
  for l:file in a:old.files
    let l:before[l:file[0]] = l:file
  endfor
  for l:file in a:current.files
    if !has_key(l:before, l:file[0])
      call add(l:out.new.files, l:file)
      continue
    endif
    let l:old = remove(l:before, l:file[0])
    let l:old_kinds = map(copy(l:old[1]), 'a:old.kinds[v:val]')
    let l:kinds = map(copy(l:file[1]), 'a:current.kinds[v:val]')
    if l:old[3] ==# l:file[3] && l:old_kinds ==# l:kinds
      call add(l:out.existing.files, l:file)
      continue
    endif
    let l:delta = s:compare_rows(l:old_kinds, s:check_rows(l:old)[3], l:kinds, l:file[3])
    for l:status in filter(['new', 'existing', 'resolved'], '!empty(l:delta[v:val])')
      call add(l:out[l:status].files, s:with_rows(l:status ==# 'resolved' ? l:old : l:file, l:delta[l:status]))
    endfor
  endfor
  " And the files that have none any more.
  for l:file in a:old.files
    if has_key(l:before, l:file[0])
      call add(l:out.resolved.files, s:check_rows(l:file))
    endif
  endfor
  call sort(l:out.resolved.files, {a, b -> a[0] ==# b[0] ? 0 : a[0] ># b[0] ? 1 : -1})
  return l:out
endfunction

" No git -C (EL7). The command is fixed, paths are literal and shell-quoted.
" It is one for sh; the user's shell may be csh.
function! s:git(root, args) abort
  let l:result = system('/bin/sh -c ' . shellescape('cd ' . shellescape(a:root) . ' && LC_ALL=C GIT_LITERAL_PATHSPECS=1 git ' . a:args))
  if v:shell_error
    throw 'Lint: Git failed: ' . trim(l:result)
  endif
  return l:result
endfunction

function! s:changes(root) abort
  if !executable('git')
    throw 'Lint: use :cvlintbaseline now and :cvlintnew later: Git required, and there is none here'
  endif
  " The filelist may name files beside the toml's directory (sim/ and rtl/):
  " all of the repository, those below root under root's own spelling (a
  " symlink stays), the others by their real path.
  let l:prefix = trim(s:git(a:root, 'rev-parse --show-prefix || true'), "\n", 2)
  let l:top = empty(l:prefix) ? a:root : trim(s:git(a:root, 'rev-parse --show-toplevel'), "\n", 2)
  let l:Path = {p -> stridx(p, l:prefix) == 0 ? a:root . '/' . p[len(l:prefix) :] : l:top . '/' . p}
  let l:files = {}
  let l:head = trim(s:git(a:root, 'rev-parse --verify -q HEAD || test $? = 1'))
  if !empty(l:head) && l:head !~# '^[0-9a-f]\+$'
    throw 'Lint: invalid Git revision'
  endif
  " Vim system() represents NUL separators as SOH.
  let l:cmd = empty(l:head) ? 'ls-files --cached' : 'diff --relative --no-renames --no-ext-diff --name-only ' . l:head
  for l:p in split(s:git(l:top, l:cmd . ' -z -- .'), "\x01")
    let l:files[l:Path(l:p)] = empty(l:head) ? 1 : 0
  endfor
  for l:p in split(s:git(l:top, 'ls-files --others --exclude-standard -z -- .'), "\x01")
    let l:files[l:Path(l:p)] = 1
  endfor
  return {'files': l:files, 'head': l:head, 'root': a:root}
endfunction

" a:file (see cavim#lint#compact()) with the rows that a:diff changed, or [].
function! s:changed(diff, mode, file) abort
  let l:path = a:file[0]
  if !has_key(a:diff.files, l:path) && stridx(l:path, a:diff.root . '/') != 0
    let l:path = resolve(l:path)
  endif
  if !has_key(a:diff.files, l:path)
    return []
  endif
  if a:mode ==# 'files' || a:diff.files[l:path]
    return a:file
  endif
  let l:ranges = []
  let l:cmd = 'diff --no-renames --no-ext-diff --no-textconv --no-color -U0 ' . a:diff.head . ' -- ' . shellescape(l:path)
  for l:line in split(s:git(a:diff.root, l:cmd), "\n")
    let l:m = matchlist(l:line, '^@@ -[0-9,]\+ +\(\d\+\)\%(,\(\d\+\)\)\= @@')
    if !empty(l:m)
      call add(l:ranges, [str2nr(l:m[1]), str2nr(l:m[1]) + (empty(l:m[2]) ? 1 : str2nr(l:m[2]))])
    endif
  endfor
  " Both are sorted.
  let [l:rows, l:i] = [[], 0]
  for l:r in a:file[3]
    while l:i < len(l:ranges) && l:ranges[l:i][1] <= l:r[0]
      let l:i += 1
    endwhile
    if l:i < len(l:ranges) && l:ranges[l:i][0] <= l:r[0]
      call add(l:rows, l:r)
    endif
  endfor
  return empty(l:rows) ? [] : s:with_rows(a:file, l:rows)
endfunction

function! s:collect(root, config, saved) abort
  let l:outside = {}
  for l:b in getbufinfo({'bufmodified': 1, 'bufloaded': 1})
    if stridx(l:b.name, a:root . '/') != 0
      " Maybe of this project all the same: the findings tell.
      let l:outside[l:b.name] = 1
      if cavim#lsp#is_attached(l:b.bufnr)
        call listener_flush(l:b.bufnr)
      endif
      continue
    endif
    if l:b.name =~# '/lazyverilog\.toml$' || cavim#preproc#is_filelist(l:b.name) || (a:saved && index(cavim#config().extensions, fnamemodify(l:b.name, ':e')) >= 0)
      throw 'Lint: save changes first: ' . l:b.name
    endif
    if cavim#lsp#is_attached(l:b.bufnr)
      call listener_flush(l:b.bufnr)
    endif
  endfor
  let l:found = cavim#lint#collect(1, 1)
  if l:found is v:null
    return v:null
  endif
  if a:config !=# s:config(a:root)
    throw 'Lint: configuration changed during lint, run again'
  endif
  for l:file in a:saved ? l:found.files : []
    if has_key(l:outside, l:file[0])
      throw 'Lint: save changes first: ' . l:file[0]
    endif
  endfor
  " Membership is determined by the server's compilation group, including
  " files outside the project directory named by its filelist.
  return l:found
endfunction

" a:full: all findings of the check, and what it left out (cavim#lint#collect()).
function! s:show(command, groups, category, full, ...) abort
  let l:table = {'files': [], 'kinds': [], 'whole': []}
  for [l:status, l:found] in a:groups
    let l:current = l:found.kinds is a:full.kinds
    let l:of_all = cavim#lint#ranks(l:found.kinds, l:current ? get(a:full, 'syntax', []) : [])
    let l:codes = {}
    for [l:k, l:code] in l:current ? get(a:full, 'codes', []) : []
      let l:codes[l:k] = ' [' . l:code . ']'
    endfor
    let l:ranks = repeat([0], len(l:table.kinds))
    let l:number = repeat([-1], len(l:found.kinds))  " of each kind in the list
    for l:k in uniq(sort(flattennew(map(copy(l:found.files), 'v:val[1]')), 'n'))
      let [l:type, l:class, l:text] = l:found.kinds[l:k]
      let l:cat = cavim#lintdelta#category({'class': l:class, 'text': l:text})
      let l:text = (empty(l:class) ? '' : l:class . ' ') . l:text
      let l:number[l:k] = len(l:table.kinds)
      call add(l:ranks, l:of_all[l:k])
      call add(l:table.kinds, [l:type, '[' . l:status . '/' . l:cat . '] ' . l:text . get(l:codes, l:k, ''), l:cat, split(l:text, "\n", 1)])
    endfor
    let l:part = cavim#lint#arrange(map(copy(l:found.files),
          \ '[v:val[0], map(copy(v:val[1]), "l:number[v:val]"), v:val[2], v:val[3]]'), l:table.kinds, l:ranks)
    call extend(l:table.files, l:part.files)
    call extend(l:table.whole, get(l:part, 'whole', l:part.files))
  endfor
  let l:counts = cavim#qf#counts(l:table, 'category')
  if !empty(a:category)
    let l:table = cavim#qf#matching(l:table, {'category': a:category})
  endif
  call cavim#lint#show('Cavim Lint' . a:command, l:table, 1)
  let l:summary = join(map(sort(keys(l:counts)), 'v:val . "=" . l:counts[v:val]'), ' ')
  if a:command ==# 'Baseline'
    let l:text = printf('LintBaseline: saved with %d finding(s)%%s; :cvlintnew lists what is new', cavim#qf#size(a:full))
    call cavim#lint#tell(printf(l:text . ' since then', empty(l:summary) ? '' : ' (' . l:summary . ')'), printf(l:text, ''), a:full)
    return
  endif
  let l:short = printf('Lint%s: %d shown, %d current. %s', a:command, cavim#qf#size(l:table), cavim#qf#size(a:full), join(a:000))
  call cavim#lint#tell(l:short . (empty(a:000) || empty(l:summary) ? '' : ' ') . l:summary, trim(l:short, ' .', 2), a:full)
endfunction

function! cavim#lintdelta#run(command, args) abort
  try
    let l:args = split(tolower(a:args))
    let l:cat = !empty(l:args) && index(s:categories, l:args[-1]) >= 0 ? remove(l:args, -1) : ''
    let l:modes = get({'Changed': ['files','lines'], 'New': ['new','existing','resolved','all']}, a:command, ['full'])
    let l:mode = get(l:args, 0, l:modes[0])
    if len(l:args) > 1 || index(l:modes, l:mode) < 0
      throw 'Lint: expected ' . join(l:modes, '/') . ' then optional ' . join(s:categories, '/')
    endif
    let l:root = cavim#lint#project_root(expand('%:p'))
    let l:config = s:config(l:root)
    let l:path = s:baseline(l:root, l:config)
    if a:command ==# 'Report'
      if get(s:last, 'config', {}) !=# l:config
        throw 'Lint: no current project report. Run :CvLintChanged, :CvLintBaseline or :CvLintNew'
      endif
      return s:show(a:command, [['full', s:last.found]], l:cat, s:last.found)
    elseif a:command ==# 'New'
      let [l:old, l:older] = s:load(l:path, l:config)
    elseif a:command ==# 'Changed'
      let l:diff = s:changes(l:root)
    elseif filereadable(l:path) && !cavim#ui#confirm('Replace lint baseline for ' . l:root . '?', "&Replace\n&Cancel", 2)
      return
    endif
    let l:more = []
    let l:full = s:collect(l:root, l:config, a:command ==# 'Changed')
    if l:full is v:null
      return
    endif
    if a:command ==# 'Baseline'
      call s:save(l:path, l:config, l:full)
      let l:groups = [['baseline', l:full]]
    elseif a:command ==# 'New'
      let l:delta = cavim#lintdelta#compare(l:old, l:full)
      let l:groups = map(l:mode ==# 'all' ? ['new','existing','resolved'] : [l:mode], '[v:val, l:delta[v:val]]')
      let l:more = [printf('new=%d existing=%d resolved=%d',
            \ cavim#qf#size(l:delta.new), cavim#qf#size(l:delta.existing), cavim#qf#size(l:delta.resolved)) . (l:older ? ' (baseline of an older filelist)' : '')]
    else
      let l:groups = [[l:mode, {'kinds': l:full.kinds,
            \ 'files': filter(map(copy(l:full.files), {_, f -> s:changed(l:diff, l:mode, f)}), '!empty(v:val)')}]]
    endif
    let s:last = {'config': l:config, 'found': l:full}
    call call('s:show', [a:command, l:groups, l:cat, l:full] + l:more)
  catch /^Lint:\|^Vim/
    call cavim#ui#warn('Lint' . a:command . ': ' . substitute(v:exception, '\C^Lint: ', '', ''))
  endtry
endfunction

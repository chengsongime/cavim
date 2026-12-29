" The documents of the bundle say what the code does: names of commands and
" options, defaults, links, tests.  Runs in the bundle too, where a link to a
" document that is not shipped leads nowhere.
execute 'source' fnameescape(expand('<sfile>:p:h') . '/lib.vim')
scriptencoding utf-8

let s:docs = g:cv_root . '/docs/'
let s:shipped = ['QUICKSTART', 'MANUAL', 'KNOWN_ISSUES', 'CHANGELOG', 'EXTRAS', 'PARITY', 'ARCHITECTURE', 'RTL_STYLE']
call TEqual(filter(copy(s:shipped), '!filereadable(s:docs . v:val . ".md")'), [], 'the documents are here')

" README.txt lies on top of the bundle, in the source tree beside install.sh.
let s:readme = g:cv_root . '/scripts/el7/bundle/README.txt'
if !filereadable(s:readme)
  let s:readme = fnamemodify(g:cv_root, ':h:h:h:h:h:h:h:h') . '/README.txt'
endif
call TTrue(filereadable(s:readme), 'README.txt of the bundle')
let s:text = {'README.txt': readfile(s:readme)}
for s:d in s:shipped
  let s:text[s:d . '.md'] = readfile(s:docs . s:d . '.md')
endfor

" All matches of pat in the lines, [match, line].
function! s:matches(lines, pat) abort
  let l:out = []
  for l:l in a:lines
    let l:at = 0
    while 1
      let [l:m, l:from, l:to] = matchstrpos(l:l, a:pat, l:at)
      if l:from < 0
        break
      endif
      call add(l:out, [l:m, l:l])
      let l:at = max([l:to, l:from + 1])
    endwhile
  endfor
  return l:out
endfunction

" --- commands ------------------------------------------------------------------------
let s:names = map(cavim#commands#names() + ['Cv'], 'tolower(v:val)')
let s:old = map(keys(cavim#commands#old()), 'tolower(v:val)')
let s:bad = []
let s:seen = 0
for [s:file, s:lines] in items(s:text)
  for [s:m, s:l] in s:matches(s:lines, '\c\%(^\|[^[:alnum:]:_/.]\):\%(''<,''>\)\?\zs\%(cv\|vcs\|verdi\|spyglass\)\a*')
    let s:seen += 1
    if index(s:names, tolower(s:m)) < 0 && !(index(s:old, tolower(s:m)) >= 0 && s:file ==# 'MANUAL.md' && s:l =~# '^|')
      call add(s:bad, s:file . ': :' . s:m)
    endif
  endfor
endfor
call TTrue(s:seen > 300, 'commands found in the documents: ' . s:seen)
call TEqual(s:bad, [], 'every command of the documents is one')
let s:bad = []
for s:file in ['README.txt', 'QUICKSTART.md', 'KNOWN_ISSUES.md', 'CHANGELOG.md']
  for [s:m, s:l] in s:matches(s:text[s:file], '\C:\zs\l\w\+\>')
    if index(s:old, s:m) >= 0
      call add(s:bad, s:file . ': :' . s:m)
    endif
  endfor
endfor
call TEqual(s:bad, [], 'no earlier name in the documents for users')
let s:manual = join(s:text['MANUAL.md'], "\n")
call TEqual(filter(copy(s:names), 's:manual !~# "\\c:" . v:val . "\\>"'), [], 'every command is in the manual')

" --- options -------------------------------------------------------------------------
let s:defaults = {}
for [s:k, s:v] in items(cavim#defaults())
  if type(s:v) == v:t_dict && !empty(s:v)
    for [s:k2, s:v2] in items(s:v)
      let s:defaults[s:k . '.' . s:k2] = s:v2
    endfor
  else
    let s:defaults[s:k] = s:v
  endif
  unlet s:v
endfor
let s:table = {}
let s:in = 0
for s:l in s:text['MANUAL.md']
  if s:l ==# '| 键 | 默认 | 说明 |'
    let s:in = 1
  elseif s:in && s:l !~# '^|'
    break
  elseif s:in && s:l =~# '^| `'
    let s:cells = split(s:l, ' | ')
    let s:keys = map(split(s:cells[0], ' / '), 'matchstr(v:val, "`\\zs[^`]*")')
    let s:values = split(s:cells[1], ' / ')
    call map(s:keys, 'v:key == 0 || v:val =~# "\\." || s:keys[0] !~# "\\." ? v:val : matchstr(s:keys[0], ".*\\.") . v:val')
    for s:i in range(len(s:keys))
      let s:table[s:keys[s:i]] = get(s:values, s:i, s:values[-1])
    endfor
  endif
endfor
" Defaults that the table says in words, and what the code has for them.
let s:words = {'空': '', '自动查找': '', '当前 Vim': '', '服务端配置': v:null, '`<项目根>/.cache/lazyverilog/eda`': '', '`project`': 'project'}
call TEqual(filter(sort(keys(s:defaults)), '!has_key(s:table, v:val)'), [], 'every option is in the manual')
call TEqual(filter(sort(keys(s:table)), '!has_key(s:defaults, v:val) && v:val !~# "^test_"'), [], 'every option of the manual is one')
for s:k in filter(sort(keys(s:defaults)), 'has_key(s:table, v:val)')
  let s:said = s:table[s:k]
  call TEqual(has_key(s:words, s:said) ? s:words[s:said] : eval(matchstr(s:said, '^`\zs.*\ze`$')), s:defaults[s:k], 'default of ' . s:k)
endfor

" Examples of settings name options that exist.
let s:seen = 0
let s:bad = []
for [s:file, s:lines] in items(s:text)
  for [s:m, s:l] in s:matches(split(substitute(join(s:lines, "\n"), '\n\s*\\', '', 'g'), "\n"), 'g:cavim = \zs{.*}')
    let s:seen += 1
    for [s:k, s:v] in items(eval(s:m))
      for s:key in type(s:v) == v:t_dict && !has_key(s:defaults, s:k) ? map(keys(s:v), 's:k . "." . v:val') : [s:k]
        if !has_key(s:defaults, s:key)
          call add(s:bad, s:file . ': ' . s:key)
        endif
      endfor
      unlet s:v
    endfor
  endfor
endfor
call TTrue(s:seen >= 5, 'examples of g:cavim: ' . s:seen)
" And those of [eda], which has the same names.
let s:seen = 0
for s:file in keys(s:text)
  let s:section = ''
  for s:line in s:text[s:file]
    if s:line =~# '^\[\|^```'
      let s:section = matchstr(s:line, '^\[\zs[^]]*')
    elseif s:section ==# 'eda' && s:line =~# '^\w\+ *='
      let s:seen += 1
      if !has_key(s:defaults, 'eda.' . matchstr(s:line, '^\w\+'))
        call add(s:bad, s:file . ': [eda] ' . s:line)
      endif
    endif
  endfor
endfor
call TTrue(s:seen >= 5, 'examples of [eda]: ' . s:seen)
call TEqual(s:bad, [], 'options of the examples exist')

" --- links ---------------------------------------------------------------------------
" The anchor GitHub makes of a heading.
function! s:anchor(heading) abort
  let l:s = substitute(tolower(a:heading), '\[\([^]]*\)\]([^)]*)', '\1', 'g')
  return substitute(substitute(l:s, '[][`~!@#$%^&*()+=<>?,./:;"''|\\{}，。、；：？！“”‘’（）《》【】…·]', '', 'g'), ' ', '-', 'g')
endfunction
function! s:anchors(file) abort
  let l:out = []
  let l:code = 0
  for l:l in readfile(a:file)
    if l:l =~# '^\s*```'
      let l:code = !l:code
    elseif !l:code && l:l =~# '^#\+ '
      call add(l:out, s:anchor(matchstr(l:l, '^#\+ \+\zs.*')))
    endif
  endfor
  return l:out
endfunction
let s:seen = 0
let s:bad = []
for s:d in s:shipped
  for [s:m, s:l] in s:matches(s:text[s:d . '.md'], '\](\zs[^) ]\+\ze)')
    if s:m =~# '^\w\+://'
      continue
    endif
    let s:seen += 1
    let [s:path; s:rest] = split(s:m, '#', 1)
    let s:path = s:path ==# '' ? s:docs . s:d . '.md' : simplify(s:docs . s:path)
    if !filereadable(s:path) && !isdirectory(s:path)
      call add(s:bad, s:d . '.md: ' . s:m)
    elseif !empty(s:rest) && index(s:anchors(s:path), s:rest[0]) < 0
      call add(s:bad, s:d . '.md: no heading ' . s:m)
    endif
  endfor
endfor
call TTrue(s:seen > 40, 'links in the documents: ' . s:seen)
call TEqual(s:bad, [], 'every relative link leads somewhere')

" --- what a user without network needs is in the bundle ------------------------------
let s:txt = join(s:text['README.txt'], "\n")
for s:d in ['QUICKSTART', 'MANUAL', 'KNOWN_ISSUES', 'CHANGELOG', 'EXTRAS', 'RTL_STYLE']
  call TTrue(stridx(s:txt, s:d . '.md') >= 0, 'README.txt names ' . s:d . '.md')
endfor
for s:h in ['使用规则', '报告问题', '退回旧版本', '几个人共用一份', '卸载']
  call TTrue(index(s:text['README.txt'], s:h) >= 0, 'README.txt has a section ' . s:h)
endfor
for s:h in ['使用规则', '报告问题', '退回旧版本']
  call TTrue(index(s:text['QUICKSTART.md'], '## ' . s:h) >= 0, 'QUICKSTART has a section ' . s:h)
endfor
let s:issues = s:text['KNOWN_ISSUES.md']
for s:pat in ['其他版本没有试过', 'RHEL 7\.0', 'NFS']
  call TTrue(match(s:issues, '^|.*' . s:pat) >= 0, 'known issues: ' . s:pat . ' was not tried')
endfor
let s:rows = filter(copy(s:issues), 'v:val =~# "^|" && v:val !~# "^|-"')
call TTrue(len(s:rows) > 20, 'known issues: ' . len(s:rows))
call TEqual(filter(copy(s:rows), 'v:val !~# "^| \\S.* | \\S.* |$"'), [], 'each with a way around, or that there is none')

" CHANGELOG: every release has the three parts, newest first.
let s:part = []
let s:versions = []
let s:bad = []
for s:l in s:text['CHANGELOG.md'] + ['## end']
  if s:l =~# '^## '
    if !empty(s:versions) && s:part !=# ['新增', '修复', '默认值变化']
      call add(s:bad, s:versions[-1])
    endif
    let s:part = []
    call add(s:versions, matchstr(s:l, '^## \zs\S*'))
  elseif s:l =~# '^### '
    call add(s:part, s:l[4:])
  endif
endfor
call remove(s:versions, -1)
call TEqual(s:bad, [], 'every release has 新增, 修复 and 默认值变化')
call TEqual(filter(s:versions[1:], 'v:val !~# "^\\(20\\d\\{6}-\\x\\{7}\\|\\d\\+\\.\\d\\+\\.\\d\\+\\)$"'), [], 'versions are date-commit or x.y.z')
let s:dates = filter(map(copy(s:versions), 'matchstr(v:val, "^20\\d\\{6}")'), 'v:val !=# ""')
call TEqual(s:dates, reverse(sort(copy(s:dates))), 'newest first')

" --- PARITY names tests that exist ---------------------------------------------------
let s:parity = s:text['PARITY.md']
call TEqual(filter(uniq(sort(map(s:matches(s:parity, '\<test_\w\+'), 'v:val[0]'))),
      \ '!filereadable(g:cv_root . "/tests/" . v:val . ".vim")'), [], 'the tests of PARITY exist')
call TEqual(filter(copy(s:parity), 'v:val =~# "^|" && v:val !~# "^|\\(-\\| 功能 |\\)" && v:val !~# "\\<test_"'), [],
      \ 'every feature of PARITY names a test')

call TDone('test_docs')

" docs/MANUAL.md goes with the bundle: it has every [format*], [autoinst] and [autoff]
" option of the template of :cvprojectnew and of the server's example file, with the
" value the template writes, and the generated lazyverilog.toml points there.
execute 'source' fnameescape(expand('<sfile>:p:h') . '/lib.vim')
let s:manual = readfile(g:cv_root . '/docs/MANUAL.md')
let s:from = match(s:manual, '^### 格式、AutoInst、AutoFF 选项$')
call TTrue(s:from >= 0, 'the section')

" {section: {option: [default, template]}}; a row can hold several options.
let s:table = {}
let s:section = ''
for s:line in s:from < 0 ? [] : s:manual[s:from + 1 : match(s:manual, '^### ', s:from + 1)]
  let s:cells = split(s:line, '\s*|\s*', 1)[1:]
  let s:title = matchstr(get(s:cells, 0, ''), '^\*\*`\[\zs[a-z_.]\+')
  if !empty(s:title)
    let s:section = s:title
    let s:table[s:section] = {}
  elseif get(s:cells, 0, '') =~# '^`'
    let s:names = split(substitute(s:cells[0], '`', '', 'g'), '、')
    let s:range = matchlist(s:cells[0], '`section1_min_width` … `section\(\d\)_min_width`')
    if !empty(s:range)
      let s:names = map(range(1, s:range[1]), '"section" . v:val . "_min_width"')
    endif
    let s:values = split(substitute(s:cells[2], '`', '', 'g'), '、')
    for s:i in range(len(s:names))
      let s:table[s:section][s:names[s:i]] = substitute(get(s:values, s:i, get(s:values, 0, '')), '^各 ', '', '')
    endfor
  endif
endfor

function! s:options(file) abort
  let [l:out, l:section] = [[], '']
  for l:line in readfile(a:file)
    let l:title = matchstr(l:line, '^\s*\[\zs[a-z_.]\+\ze\]')
    if !empty(l:title)
      let l:section = l:title
      continue
    endif
    let l:m = matchlist(l:line, '^\(# \)\=\([a-z][a-z0-9_]*\) = \("[^"]*"\|[^ #]\+\)')
    if !empty(l:m) && l:section =~# '^\%(format\|autoinst$\|autoff$\)'
      call add(l:out, [l:section, l:m[2], empty(l:m[1]) ? l:m[3] : ''])
    endif
  endfor
  return l:out
endfunction

let s:all = s:options(g:cv_root . '/templates/lazyverilog.toml')
call TTrue(len(s:all) > 25, 'options of the template: ' . len(s:all))
call TEqual(filter(copy(s:all), 'get(get(s:table, v:val[0], {}), v:val[1], "missing") !=# v:val[2]'), [],
      \ 'the manual has each with the value of the template')
" The options of the server (reference/ is not shipped: not in an installed bundle).
if isdirectory(g:cv_root . '/reference')
  let s:all = s:options(g:cv_root . '/reference/LazyVerilog/lazyverilog.toml')
  call TTrue(len(s:all) > 60, 'options of the server: ' . len(s:all))
  call TEqual(filter(copy(s:all), '!has_key(get(s:table, v:val[0], {}), v:val[1])'), [], 'the manual has each')
endif

call TMatch(join(cavim#toml#text(tempname())[0:3], "\n"), 'docs/MANUAL\.md', 'lazyverilog.toml points to it')
call TDone('test_manual_options')

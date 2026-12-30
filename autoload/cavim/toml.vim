" :CvProjectNew [dir] (review item 9): write the bundled cavim.toml template
" (templates/cavim.toml) into a project directory.  Never overwrites.
"   no dir: the version-control checkout of the current file (never the home
"   directory, see cavim#lsp#checkout_root()), else the current directory;
"   asks before writing there.  A cavim.toml that already applies to
"   the current file is reported instead.
"   vcode: the only .f file in the directory or one level below, or the one
"   chosen among several; otherwise left as a commented example.
"   The layout keys that the project's own files answer clearly are measured,
"   the rest is the house style.

let s:template = expand('<sfile>:p:h:h:h') . '/templates/cavim.toml'

" The *.f files in dir and one level below, relative to it.
function! s:filelists(dir) abort
  let l:dir = cavim#eda#glob_dir(a:dir)
  return map(glob(l:dir . '/*.f', 0, 1) + glob(l:dir . '/*/*.f', 0, 1), 'v:val[len(a:dir) + 1 :]')
endfunction

" For :CvInfo: that no cavim.toml applies to the current file, and the
" filelists one could name.
function! cavim#toml#none() abort
  let l:fl = s:filelists(s:project_dir(expand('%:p')))
  return 'none: no cavim.toml (' . (empty(l:fl) ? '' : join(l:fl[:3], ', ') . (len(l:fl) > 4 ? ', ...' : '') . ' found; ')
        \ . ':cvprojectnew writes one)'
endfunction

" Say it once for each project, when the first file of it is open: names, macros and
" widths are guesses then.
let s:told = {}
function! cavim#toml#tell(bnr) abort
  let l:path = fnamemodify(bufname(a:bnr), ':p')
  if !empty(cavim#eda#find_toml(l:path))
    return
  endif
  let l:dir = s:project_dir(l:path)
  if !has_key(s:told, l:dir)
    let s:told[l:dir] = 1
    " Not below the line of the :edit, when that command is still running: two lines
    " ask for "Press ENTER".
    redraw
    call cavim#ui#result('no cavim.toml: :cvprojectnew writes one; no filelist is read for ' . fnamemodify(l:path, ':t')
          \ . s:found(l:dir))
  endif
endfunction

function! s:found(dir) abort
  let l:fl = s:filelists(a:dir)
  return empty(l:fl) ? '' : ' (found: ' . join(l:fl[:3], ', ') . (len(l:fl) > 4 ? ', ...' : '') . ')'
endfunction

" Where :CvProjectNew writes for the file or directory path.
function! s:project_dir(path) abort
  let l:dir = cavim#lsp#checkout_root(empty(a:path) ? getcwd() : a:path)
  return substitute(empty(l:dir) ? getcwd() : l:dir, '/\+$', '', '')
endfunction

" The template text for directory dir; for :CvProjectNew with what it chose and
" measured: {'filelist', 'run_dir', 'layout': see s:measure()}.
function! cavim#toml#text(dir, ...) abort
  let l:with = a:0 ? a:1 : {}
  let l:fl = s:filelists(a:dir)
  let l:chosen = get(l:with, 'filelist', len(l:fl) == 1 ? l:fl[0] : '')
  if !empty(l:chosen)
    let l:vcode = 'vcode = "' . l:chosen . '"   # the project filelist'
  else
    let l:vcode = '# vcode = "rtl/files.f"   # the project filelist'
          \ . (empty(l:fl) ? '' : ' (found: ' . join(l:fl, ', ') . ')')
  endif
  let l:lines = map(readfile(s:template), 'v:val ==# "@VCODE@" ? l:vcode : v:val')
  if !empty(get(l:with, 'run_dir', ''))
    let l:at = match(l:lines, '^# run_dir = ')
    let l:lines[l:at] = 'run_dir = "' . l:with.run_dir . '"   # the paths in the filelist are relative to this directory'
  endif
  for l:m in get(l:with, 'layout', [])
    let l:text = l:m.key . ' = ' . l:m.value . '   # ' . get(l:m, 'why', 'measured: ' . l:m.files)
    let l:from = index(l:lines, '[' . l:m.section . ']')
    let l:to = match(l:lines, '^\s*$', l:from)
    let l:at = match(l:lines, '^\%(# \)\=' . l:m.key . ' = ', l:from)
    if l:at >= 0 && l:at < l:to
      let l:lines[l:at] = l:text
    endif
  endfor
  return l:lines
endfunction

" The code of the project that filelist (relative to dir, '': none) names, at most 80
" files spread over it: [files, run_dir ('' when its paths are relative to dir)].
function! s:sources(dir, filelist) abort
  let [l:files, l:run_dir] = [[], '']
  if empty(a:filelist)
    let l:dir = cavim#eda#glob_dir(a:dir)
    for l:sub in ['', '*/', '*/*/']
      let l:files += glob(l:dir . '/' . l:sub . '*.sv', 0, 1) + glob(l:dir . '/' . l:sub . '*.v', 0, 1)
    endfor
  else
    let [l:files, l:run_dir; l:rest] = s:sources_of(a:dir, a:filelist, 0)
  endif
  let l:step = max([1, (len(l:files) + 79) / 80])
  return [filter(copy(l:files), 'v:key % l:step == 0'), l:run_dir]
endfunction

" All of them, or the first limit ones (0: no limit); behind them how many entries were
" read, and whether there are more files.
function! s:sources_of(dir, filelist, limit) abort
  let l:list = a:dir . '/' . a:filelist
  let l:own = fnamemodify(l:list, ':h')
  let l:here = s:listed(a:dir, l:list, a:dir, a:limit)
  let l:there = l:own ==# a:dir ? [[]] : s:listed(a:dir, l:list, l:own, a:limit)
  return len(l:there[0]) > len(l:here[0]) ? insert(l:there, l:own[len(a:dir) + 1 :], 1) : insert(l:here, '', 1)
endfunction

" The readable Verilog files of list with its relative paths from the directory from.
function! s:listed(root, list, from, limit) abort
  let l:read = cavim#eda#project_files({'filelist': a:list, 'filelist_flag': '-f', 'root': a:root, 'run_dir': a:from, 'limit': a:limit})
  return [filter(sort(keys(l:read.files)), 'v:val =~? "\\.s\\=v$" && filereadable(v:val)'), len(l:read.files), get(l:read, 'more', 0)]
endfunction

" What the files (of the project) agree on: [{'section', 'key', 'value', 'files', 'say'}].
" Each file has one vote for what it does in at least two thirds of its own cases.
" A key is measured when at least 10 lines vote, and two thirds of the files (indent,
" module body, port list) or 80 % (the rest) agree.
function! s:measure(files) abort
  let l:kinds = ['indent', 'level', 'else', 'semi', 'paren', 'port', 'key', 'name', 'gap']
  let [l:votes, l:cases] = [{}, {}]
  for l:what in l:kinds
    let [l:votes[l:what], l:cases[l:what]] = [{}, 0]
  endfor
  for l:file in a:files
    if getfsize(l:file) > 500000
      continue
    endif
    let l:lines = readfile(l:file, '', 3000)
    let l:own = {}
    for l:what in l:kinds
      let l:own[l:what] = {}
    endfor
    " A line below a `begin` at its end.
    let l:i = match(l:lines, '\C\<begin\>\s*\%(:\s*\w\+\s*\)\=\%(//.*\)\=$')
    while l:i >= 0
      let l:j = match(l:lines, '\S', l:i + 1)
      let l:by = l:j < 0 || l:lines[l:i] =~# '^ *\t' ? 0 : match(l:lines[l:j], '\S') - match(l:lines[l:i], '\S')
      if l:by > 0 && l:by <= 8
        let l:own.indent[l:by] = get(l:own.indent, l:by, 0) + 1
      endif
      let l:i = match(l:lines, '\C\<begin\>\s*\%(:\s*\w\+\s*\)\=\%(//.*\)\=$', l:i + 1)
    endwhile
    " The items of a module that stand furthest to the left.
    let l:items = map(filter(copy(l:lines), 'v:val =~# "\\C^\\s*\\%(assign\\|always\\w*\\)\\>"'), 'match(v:val, "\\S")')
    if !empty(l:items)
      let l:own.level[min(l:items) > 0] = len(l:items)
    endif
    let l:own.else[1] = len(filter(copy(l:lines), 'v:val =~# "\\C^\\s*else\\>" && v:key && l:lines[v:key - 1] =~# "\\C^\\s*end\\s*$"'))
    let l:own.else[0] = len(filter(copy(l:lines), 'v:val =~# "\\C^\\s*end\\s\\+else\\>"'))
    let l:decl = filter(copy(l:lines), 'v:val =~# "\\C^\\s*\\%(logic\\|reg\\|wire\\)\\>[^;,=()]*\\w\\s*;"')
    let l:own.semi[1] = len(filter(copy(l:decl), 'v:val =~# "\\s;"'))
    let l:own.semi[0] = len(l:decl) - l:own.semi[1]
    let l:conn = filter(copy(l:lines), 'v:val =~# "^\\s*\\.\\w\\+\\s*(\\s*[^() ].*)\\s*,\\=\\s*$"')
    let l:own.paren[1] = len(filter(copy(l:conn), 'v:val =~# "^\\s*\\.\\w\\+\\s*(\\s"'))
    let l:own.paren[0] = len(l:conn) - l:own.paren[1]
    " The `) (` between the parameters and the ports of a module.
    let l:head = filter(copy(l:lines), 'v:val =~# "\\C^\\s*\\%(\\%(module\\|parameter\\)\\>.*\\)\\=)\\s*(\\s*\\%(//.*\\)\\=$"')
    let l:own.port[1] = len(filter(copy(l:head), 'v:val =~# ")\\s\\+(\\s*\\%(//.*\\)\\=$"'))
    let l:own.port[0] = len(l:head) - l:own.port[1]
    " `Width: 32,` in a pattern; a case item has no comma at its end.
    let l:keys = filter(copy(l:lines), 'v:val =~# "^\\s*\\w\\+\\s*:\\s*[^: ].*,\\s*\\%(//.*\\)\\=$"')
    let l:own.key[1] = len(filter(copy(l:keys), 'v:val =~# "^\\s*\\w\\+:"'))
    let l:own.key[0] = len(l:keys) - l:own.key[1]
    let l:names = filter(copy(l:lines), 'v:val =~# "\\C\\<begin\\s*:\\s*\\w"')
    let l:own.name[1] = len(filter(copy(l:names), 'v:val =~# "\\C\\<begin\\s\\+:\\s"'))
    let l:own.name[0] = len(l:names) - l:own.name[1]
    " Gaps of two blank lines and more: a file that has some means them.
    let l:own.gap[1] = len(filter(range(2, max([1, len(l:lines) - 1])), 'l:lines[v:val] =~# "\\S" && l:lines[v:val - 1] !~# "\\S" && l:lines[v:val - 2] !~# "\\S"'))
    for [l:what, l:count] in items(l:own)
      let l:sum = 0
      for l:n in values(l:count)
        let l:sum += l:n
      endfor
      let l:most = filter(copy(l:count), 'v:val && v:val * 3 >= l:sum * 2')
      if l:sum
        let l:cases[l:what] += l:sum
        let l:key = empty(l:most) ? 'mixed' : keys(l:most)[0]
        let l:votes[l:what][l:key] = get(l:votes[l:what], l:key, 0) + 1
      endif
    endfor
  endfor

  let l:out = []
  for [l:what, l:share, l:section, l:key, l:values] in [
        \ ['indent', 66, 'format', 'indent_size', {}],
        \ ['level', 66, 'format', 'default_indent_level_inside_outmost_block', {'0': ['0', 'module body not indented'], '1': ['1', 'module body indented']}],
        \ ['else', 80, 'format.statement', 'wrap_end_else_clauses', {'0': ['false', 'end else on one line']}],
        \ ['semi', 80, 'format.var_declaration', 'section4_min_width', {'0': ['-1', '']}],
        \ ['paren', 80, 'format.instance', 'space_inside_paren', {'1': ['true', 'blanks inside the parentheses of connections']}],
        \ ['port', 66, 'format.module', 'space_before_port_paren', {'1': ['true', 'a blank in the `) (` of a module header']}],
        \ ['key', 80, 'format.spacing', 'pattern_colon_spacing', {'1': ['"after"', '']}],
        \ ['name', 80, 'format.spacing', 'block_name_colon_spacing', {'1': ['"both"', '']}],
        \ ['gap', 80, 'format', 'keep_blank_line_count', {'1': ['true', '']}]]
    let l:sum = 0
    for l:n in values(l:votes[l:what])
      let l:sum += l:n
    endfor
    let l:most = filter(copy(l:votes[l:what]), 'v:key !=# "mixed" && v:val * 100 >= l:sum * l:share')
    if l:cases[l:what] < 10 || empty(l:most)
      continue
    endif
    let [l:value, l:n] = items(l:most)[0]
    let l:is = l:what ==# 'indent' ? [l:value, 'indent ' . l:value] : get(l:values, l:value, [])
    if !empty(l:is)
      call add(l:out, {'section': l:section, 'key': l:key, 'value': l:is[0], 'say': l:is[1],
            \ 'files': l:n . ' of ' . l:sum . ' files'})
    endif
  endfor
  " Code with a layout of its own: its hand-made tables are part of it.
  if !empty(l:out)
    call add(l:out, {'section': 'format', 'key': 'keep_aligned_tables', 'value': 'true', 'say': '',
          \ 'files': '', 'why': 'the project has a layout of its own; columns written by hand stay'})
  endif
  return l:out
endfunction

" The filelists with how many files each names, for the choice among them.  Every
" file costs an access to the disk: at most 200 of a list, and no more lists after 600.
function! s:with_sizes(dir, filelists) abort
  let [l:out, l:left] = [[], 600]
  for l:list in a:filelists
    let l:size = ''
    if l:left > 0
      let [l:files, l:run_dir, l:read, l:more] = s:sources_of(a:dir, l:list, 200)
      let l:n = len(l:files)
      let l:left -= l:read
      let l:size = l:n ? printf('   (%s%d file%s)', l:more ? 'more than ' : '', l:n, l:n == 1 ? '' : 's') : ''
    endif
    call add(l:out, l:list . l:size)
  endfor
  return l:out
endfunction

" The settings file was lazyverilog.toml until 2026-12: it is still read, and here it
" gets its new name.
function! s:is_old(toml) abort
  return fnamemodify(a:toml, ':t') ==# 'lazyverilog.toml'
endfunction

function! s:rename(old) abort
  let l:new = fnamemodify(a:old, ':h') . '/cavim.toml'
  if !cavim#ui#confirm('Rename ' . fnamemodify(a:old, ':~') . ' to cavim.toml?'
        \ . "\n(Older versions of Cavim, and LazyVerilog for Neovim, do not find it then.)", "&Rename\n&Cancel")
    call cavim#ui#echo('CvProjectNew: nothing changed; ' . fnamemodify(a:old, ':~') . ' is used as before', 'None')
    return ''
  endif
  let l:bnr = cavim#lsp#file_bufnr(a:old)
  if l:bnr > 0 && getbufvar(l:bnr, '&modified')
    call cavim#ui#error('CvProjectNew: not renamed, ' . fnamemodify(a:old, ':~') . ' has changes that are not saved')
    return ''
  elseif !empty(getftype(l:new)) || rename(a:old, l:new)
    call cavim#ui#error('CvProjectNew: could not rename ' . fnamemodify(a:old, ':~'))
    return ''
  endif
  if l:bnr > 0
    for l:win in win_findbuf(l:bnr)
      call win_execute(l:win, 'edit ' . fnameescape(l:new))
    endfor
    execute 'silent! bwipeout' l:bnr
  endif
  call cavim#index#invalidate()
  call cavim#config_changed(l:new)
  call cavim#ui#result('CvProjectNew: renamed to ' . fnamemodify(l:new, ':~') . ', the settings are the same')
  return l:new
endfunction

" For :CvInfo: what there is to say about the name of toml.
function! cavim#toml#note(toml) abort
  return s:is_old(a:toml) ? ['the old name; :cvprojectnew renames it to cavim.toml']
        \ : filereadable(fnamemodify(a:toml, ':h') . '/lazyverilog.toml') ? ['the lazyverilog.toml beside it is not read'] : []
endfunction

function! cavim#toml#command(arg) abort
  if !empty(a:arg)
    " (Vim did what expand() does: -complete=dir.  A second time a name could run.)
    let l:dir = fnamemodify(a:arg, ':p')
    if !isdirectory(l:dir)
      call cavim#ui#error('CvProjectNew: no such directory: ' . a:arg)
      return ''
    endif
  else
    let l:here = expand('%:p')
    let l:here = empty(l:here) ? getcwd() : l:here
    let l:have = cavim#eda#find_toml(l:here . (isdirectory(l:here) ? '/x' : ''))
    if s:is_old(l:have)
      return s:rename(l:have)
    elseif !empty(l:have)
      call cavim#ui#warn('CvProjectNew: this file already uses ' . fnamemodify(l:have, ':p:~') . '; nothing written')
      return ''
    endif
    let l:dir = s:project_dir(l:here)
  endif
  let l:dir = substitute(l:dir, '/\+$', '', '')
  let l:file = l:dir . '/cavim.toml'
  if s:is_old(cavim#eda#toml_in(l:dir))
    return s:rename(l:dir . '/lazyverilog.toml')
  endif
  if filereadable(l:file)
    call cavim#ui#warn('CvProjectNew: ' . fnamemodify(l:file, ':~') . ' exists; not overwritten')
    return ''
  endif
  if empty(a:arg) && !cavim#ui#confirm('Write ' . fnamemodify(l:file, ':~') . '?', "&Write\n&Cancel")
    call cavim#ui#echo('CvProjectNew: nothing written', 'None')
    return ''
  endif
  let l:lists = s:filelists(l:dir)
  let l:with = {'filelist': get(l:lists, 0, '')}
  if len(l:lists) > 1
    let l:which = cavim#ui#select(s:with_sizes(l:dir, l:lists) + ['none of them (write it later)'],
          \ 'Which filelist is the project?')
    let l:with.filelist = l:which < 0 || l:which >= len(l:lists) ? '' : l:lists[l:which]
  endif
  call cavim#ui#progress('CvProjectNew: reading the source files...')
  let [l:files, l:with.run_dir] = s:sources(l:dir, l:with.filelist)
  let l:with.layout = s:measure(l:files)
  redraw
  call writefile(cavim#toml#text(l:dir, l:with), l:file)
  " writefile() fires no BufWritePost: tell the server and the caches what a
  " save of the file would have, or the session keeps its no-config view
  " (no include dirs, so `WIDTH-1:0 reads [-1:0]) until Vim restarts.
  call cavim#index#invalidate()
  call cavim#config_changed(l:file)
  call cavim#ui#open_file(l:file, 'edit')
  let l:say = filter(map(copy(l:with.layout), 'v:val.say'), '!empty(v:val)')
  call cavim#ui#result('CvProjectNew: wrote ' . fnamemodify(l:file, ':~') . (empty(l:with.filelist) ? '; set vcode, the filelist' : '')
        \ . '; ' . (empty(l:say) ? 'layout, ' : '') . 'names and #DLY are the house style (change them there)'
        \ . (empty(l:say) ? '' : '; measured in your files: ' . join(l:say, ', ')))
  return l:file
endfunction

" [format] default_indent_level_inside_outmost_block of the cavim.toml
" that applies to path (upstream default 1 when there is none or the key is
" absent): typed indentation (indent/systemverilog.vim) follows it, so a
" project whose :cvformat keeps module bodies in column 0 types them there too
" (review item 59).
function! cavim#toml#module_indent(path) abort
  let l:value = cavim#toml#value(a:path, 'format', 'default_indent_level_inside_outmost_block')
  return l:value !~# '^\d' || str2nr(l:value) > 0
endfunction

" What stands behind `key =` in [section] of the cavim.toml that applies to
" path, a string without its quotes; '' without one.
function! cavim#toml#value(path, section, key) abort
  let l:toml = cavim#eda#find_toml(a:path)
  let l:section = ''
  for l:line in empty(l:toml) ? [] : readfile(l:toml)
    let l:m = matchlist(l:line, '^\s*\[\s*\([^]]\{-}\)\s*\]')
    if !empty(l:m)
      let l:section = l:m[1]
      continue
    endif
    let l:m = matchlist(l:line, '\C^\s*' . a:key . '\s*=\s*\%("\(\%(\\.\|[^"\\]\)*\)"\|''\([^'']*\)''\|\([^#]\{-}\)\s*\%(#.*\)\=$\)')
    if l:section ==# a:section && !empty(l:m)
      return empty(l:m[1]) ? l:m[2] . l:m[3] : substitute(l:m[1], '\\\(["\\]\)', '\1', 'g')
    endif
  endfor
  return ''
endfunction

" A number of [format] in the project of a file, '' where it is not set.
function! cavim#toml#format_number(path, key) abort
  return matchstr(cavim#toml#value(a:path, 'format', a:key), '^\d\+')
endfunction

" The blanks of one level that :cvformat writes for path; 0: no cavim.toml, or one
" without [format].
function! cavim#toml#indent_size(path) abort
  let l:format = cavim#eda#table(cavim#eda#find_toml(a:path), 'format')
  let l:size = get(l:format, 'indent_size', 2)
  return !empty(l:format) && type(l:size) == v:t_number && l:size > 0 ? l:size : 0
endfunction

" Set b:systemverilog_indent_modules, 'shiftwidth' and 'softtabstop' from the project
" unless the user set them.
function! cavim#toml#apply_indent() abort
  if !exists('b:systemverilog_indent_modules') || get(b:, 'cavim_indent_auto', 0)
    let b:systemverilog_indent_modules = cavim#toml#module_indent(expand('%:p'))
    let b:cavim_indent_auto = 1
  endif
  let b:cavim_width = {}
  let l:size = cavim#toml#indent_size(expand('%:p'))
  for l:option in ['shiftwidth', 'softtabstop']
    if s:not_the_users(l:option)
      let b:cavim_width[l:option] = getbufvar('%', '&' . l:option)
      if l:size
        call s:set_width(bufnr('%'), l:option, l:size)
      endif
    endif
  endfor
endfunction

" Whether the option has the value of Vim or of the bundle's vimrc in the current
" buffer: not one of ~/.vimrc, a plugin, or typed.  (A modeline comes after this.)
function! s:not_the_users(option) abort
  let l:value = getbufvar('%', '&' . a:option)
  let l:from = get(split(execute('verbose setlocal ' . a:option . '?'), "\n"), 1, '')
  if empty(l:from)
    return l:value == {'shiftwidth': 8, 'softtabstop': 0}[a:option]
  endif
  for l:own in [get(g:, 'cavim_vimrc', $VIM . '/vimrc'), s:script]
    for l:name in [l:own, resolve(l:own)]
      if stridx(l:from, fnamemodify(l:name, ':~')) >= 0
        return 1
      endif
    endfor
  endfor
  return 0
endfunction
let s:script = expand('<sfile>:p')

function! s:set_width(bnr, option, value) abort
  call setbufvar(a:bnr, '&' . a:option, a:value)
  let l:width = getbufvar(a:bnr, 'cavim_width', {})
  let l:width['was_' . a:option] = get(l:width, 'was_' . a:option, get(l:width, a:option, a:value))
  let l:width[a:option] = a:value
endfunction

" A cavim.toml was saved: open Verilog buffers below it follow the
" new setting.
function! cavim#toml#saved(path) abort
  let l:dir = fnamemodify(a:path, ':h') . '/'
  for l:b in getbufinfo({'bufloaded': 1})
    let l:name = fnamemodify(l:b.name, ':p')
    if stridx(l:name, l:dir) != 0
      continue
    endif
    if get(l:b.variables, 'cavim_indent_auto', 0)
      call setbufvar(l:b.bufnr, 'systemverilog_indent_modules', cavim#toml#module_indent(l:name))
    endif
    let l:width = get(l:b.variables, 'cavim_width', {})
    for l:option in ['shiftwidth', 'softtabstop']
      " (Another value than ours: the user's since.)
      if has_key(l:width, l:option) && getbufvar(l:b.bufnr, '&' . l:option) == l:width[l:option]
        let l:size = cavim#toml#indent_size(l:name)
        call s:set_width(l:b.bufnr, l:option, l:size ? l:size : get(l:width, 'was_' . l:option, l:width[l:option]))
      endif
    endfor
  endfor
endfunction

" ---- new files ------------------------------------------------------------------------

" Which of the names (the house style first, then as the file name has it) the naming
" rules of path's cavim.toml take, by the pattern key of [lint.naming] or, when
" that one is not set, module_pattern.  Without naming rules in the toml the first; with
" them switched off or without a pattern the second.
function! cavim#toml#name(path, key, names) abort
  let l:toml = cavim#eda#find_toml(a:path)
  let l:naming = cavim#eda#table(l:toml, 'lint.naming')
  if empty(l:naming)
    return a:names[0]
  endif
  let l:pattern = get(l:naming, a:key, '')
  let l:pattern = empty(l:pattern) && a:key !=# 'instance_pattern' ? get(l:naming, 'module_pattern', '') : l:pattern
  if !get(l:naming, 'enable', 0) || !get(cavim#eda#table(l:toml, 'lint'), 'enable', 1) || empty(l:pattern)
    return a:key ==# 'instance_pattern' ? a:names[0] : a:names[1]
  endif
  let l:names = copy(a:names)
  if a:key !=# 'instance_pattern' && get(l:naming, 'check_module_filename', 0) && !get(l:naming, 'filename_ignore_case', 0)
    " The name has to be that of the file, letter by letter.
    call insert(l:names, a:names[1])
  endif
  let l:regex = s:vim_regex(l:pattern)
  for l:name in empty(l:regex) ? [] : l:names
    try
      if l:name =~# l:regex
        return l:name
      endif
    catch /^Vim\%((\a\+)\)\=:E/
      break
    endtry
  endfor
  return a:key ==# 'instance_pattern' ? a:names[0] : a:names[1]
endfunction

" An ECMAScript pattern (it has to match the whole name) for =~#; '' for one with a
" group or an escape that is written otherwise in Vim.
function! s:vim_regex(pattern) abort
  if a:pattern =~# '(?[^:]\|\\[^dDwWsS.\\/$^+*?()|[\]{}-]'
    return ''
  endif
  return '\v^%(' . substitute(substitute(a:pattern, '(?:', '%(', 'g'), '[<>=@~&]', '\\&', 'g') . ')$'
endfunction

" The lines of a template of the bundle (kind: rtl, top, tb, pkg, if, header) with the
" layout and the delay rule of path's cavim.toml.
function! cavim#toml#fit(lines, kind, path) abort
  let l:toml = cavim#eda#find_toml(a:path)
  let l:format = cavim#eda#table(l:toml, 'format')
  let l:lines = copy(a:lines)
  if get(cavim#eda#table(l:toml, 'lint.statement'), 'register_delay', 1) is 0
    call filter(l:lines, 'v:val !~# "\\C^\\s*parameter\\s\\+DLY\\>"')
  endif
  if a:kind ==# 'tb'
    let l:inst = cavim#toml#name(a:path, 'instance_pattern', ['U_DUT', 'u_dut', 'i_dut', 'DUT', 'dut'])
    call map(l:lines, 'substitute(v:val, "\\C\\<U_DUT\\>", l:inst, "g")')
  endif
  if empty(l:format)
    return l:lines
  endif
  if get(cavim#eda#table(l:toml, 'format.var_declaration'), 'section4_min_width', 1) is 0
    call map(l:lines, 'substitute(v:val, " ;$", ";", "")')
  endif
  let l:size = cavim#toml#indent_size(a:path)
  let l:body = get(l:format, 'default_indent_level_inside_outmost_block', 1)
  if index(['pkg', 'if'], a:kind) >= 0
    " (The body stands one level in there already.)
    let l:body = get(l:format, 'outmost_block_units', 'all') ==# 'module' ? 0 : l:body - 1
  endif
  let l:in = 0
  for l:i in range(len(l:lines))
    let l:line = l:lines[l:i]
    let l:in = l:in && l:line !~# '\C^end\%(module\|package\|interface\)\>'
    if l:line =~# '\S' && l:line !~# '^\s*`\|^\$0$'
      let l:was = match(l:line, '\S')
      let l:now = max([0, (l:was / 4 + (l:in ? l:body : 0)) * l:size + l:was % 4])
      let l:line = repeat(' ', l:now) . l:line[l:was :]
      " A rule keeps its end column.
      let l:rule = matchstr(l:line, '^\s*//.*[^-=]\zs[-=]\{8,}$')
      if !empty(l:rule)
        let l:line = l:line[: -len(l:rule) - 1] . repeat(l:rule[0], max([4, len(l:rule) + l:was - l:now]))
      endif
      let l:lines[l:i] = l:line
    endif
    if l:line =~# '^);\|\C^\%(module\|package\)\>.*;$'
      let l:in = 1
    endif
  endfor
  return l:lines
endfunction

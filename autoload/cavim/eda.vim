" EDA tool integration: VCS and SpyGlass runs (async) and their logs/reports
" into the quickfix list.  The design comes from the project's
" cavim.toml ([design] vcode / define), the same filelist the server
" indexes, so one file drives both.

if exists('g:autoloaded_cavim_eda')
  finish
endif
let g:autoloaded_cavim_eda = 1

let s:jobs = {}

" ---------------------------------------------------------------------------
" Project: cavim.toml -> filelist, defines, work directory
" ---------------------------------------------------------------------------

function! s:cfg() abort
  return get(cavim#config(), 'eda', {})
endfunction

" A path from the filelist, the toml or an option: a leading ~, $NAME and
" ${NAME} replaced, a variable that is not set left as written (as the server
" does).  Not expand(): that takes the { of ${NAME} for a shell wildcard,
" starts a shell for every entry and leaves the name in.
function! cavim#eda#expand(path) abort
  let l:home = matchstr(a:path, '^\~\w*\ze\%(/\|$\)')
  return (empty(l:home) ? '' : expand(l:home)) . substitute(a:path[len(l:home) :],
        \ '\${\([^}]*\)}\|\$\(\w\+\)', '\=s:env(submatch(0), submatch(1) . submatch(2))', 'g')
endfunction

function! s:env(text, name) abort
  let l:value = getenv(a:name)
  return l:value is v:null ? a:text : l:value
endfunction

" s as one word of a Tcl script, whatever is in it.  Between braces where that
" is enough, as the tools' own scripts have it.
function! cavim#eda#tcl_word(s) abort
  if a:s !~# '[{}[:cntrl:]]\|\\$'
    return '{' . a:s . '}'
  endif
  return substitute(escape(a:s, '{}[]$;"\ #'), '[[:cntrl:]]', '\=printf("\\%03o", char2nr(submatch(0)))', 'g')
endfunction

" The same, a plain name without the braces.
function! s:tcl_name(s) abort
  return a:s =~# '^[A-Za-z0-9_./:@%+,=-]\+$' ? a:s : cavim#eda#tcl_word(a:s)
endfunction

" dir as it is for glob(), which would replace a $NAME in it, or have a shell run
" what stands between backticks.
function! cavim#eda#glob_dir(dir) abort
  return escape(a:dir, '*?[{`''$\')
endfunction

" The settings file of a project: cavim.toml, or in a directory without one the
" lazyverilog.toml that it was called until 2026-12 (the server does the same).
function! cavim#eda#toml_in(dir) abort
  for l:name in ['cavim.toml', 'lazyverilog.toml']
    if filereadable(a:dir . '/' . l:name)
      return a:dir . '/' . l:name
    endif
  endfor
  return ''
endfunction

" Its name for a message about the current file, or about toml: one with the old
" name must not send somebody to write a second file.
function! cavim#eda#toml_name(...) abort
  let l:toml = a:0 ? a:1 : cavim#eda#find_toml(expand('%:p'))
  return empty(l:toml) ? 'cavim.toml' : fnamemodify(l:toml, ':t')
endfunction

" Nearest cavim.toml above path ('' when none).  Not findfile(): that runs
" what stands between backticks in the name of a directory.
function! cavim#eda#find_toml(path) abort
  let l:dir = fnamemodify(empty(a:path) ? getcwd() . '/x' : a:path, ':p:h')
  while 1
    let l:toml = cavim#eda#toml_in(l:dir)
    if !empty(l:toml)
      return l:toml
    endif
    let l:parent = fnamemodify(l:dir, ':h')
    if l:parent ==# l:dir
      return ''
    endif
    let l:dir = l:parent
  endwhile
endfunction

" The lines of a toml without their comments, an array over several lines as one.
function! s:toml_lines(toml) abort
  let l:lines = []
  let l:acc = ''
  for l:raw in readfile(a:toml)
    " The comment may hold quotes and brackets of its own.
    let l:line = matchstr(l:raw, '^\%([^"''#]\|"\%([^"\\]\|\\.\)*"\|''[^'']*''\)*')
    if !empty(l:acc)
      let l:acc .= ' ' . l:line
      if l:line =~# '\]\s*$'
        call add(l:lines, l:acc)
        let l:acc = ''
      endif
    elseif l:line =~# '^\s*\w\+\s*=\s*\[' && l:line !~# '\]\s*$'
      let l:acc = l:line
    else
      call add(l:lines, l:line)
    endif
  endfor
  return l:lines
endfunction

" The settings in the sections whose names match pattern, sorted, as [section.key,
" value]: the same whatever the comments, the layout and the order.
function! cavim#eda#settings(toml, pattern) abort
  let l:out = []
  let l:section = ''
  for l:line in s:toml_lines(a:toml)
    let l:m = matchlist(l:line, '^\s*\[\s*\([^][]\{-1,}\)\s*\]\s*$')
    let l:section = empty(l:m) ? l:section : substitute(l:m[1], '["'' \t]', '', 'g')
    let l:pair = empty(l:m) && l:section =~# a:pattern ? s:toml_pair(l:line) : []
    if !empty(l:pair)
      let l:val = l:pair[1] =~# '^[["'']' ? s:toml_value(l:pair[1]) : l:pair[1]
      call add(l:out, [l:section . '.' . l:pair[0], empty(l:val) ? l:pair[1] : l:val])
    endif
  endfor
  return sort(l:out)
endfunction

" What of g:cavim.eda belongs to the project and may be in [eda] of its toml.
" The rest is about the person (which windows open) or the machine (executables).
let s:project_keys = {'top': v:t_string, 'workdir': v:t_string, 'vcs_args': v:t_list, 'spyglass_goal': v:t_string,
      \ 'spyglass_prj': v:t_list, 'spyglass_mthresh': v:t_number, 'verdi_args': v:t_list}

" KEY = VALUE as [key, value text], [] for another line.
function! s:toml_pair(line) abort
  return matchlist(a:line, '^\s*\([^=]\{-1,}\)\s*=\s*\(.\{-}\)\s*$')[1:2]
endfunction

" [eda] and [eda.wave_scope] of the toml, $NAME in them replaced as in [design].
" A value of another type is left out: the server reports it.
function! cavim#eda#read_eda(toml) abort
  let l:out = {}
  let l:section = ''
  for l:line in s:toml_lines(a:toml)
    let l:m = matchlist(l:line, '^\s*\[\s*\([^][]\{-1,}\)\s*\]\s*$')
    if !empty(l:m)
      let l:section = l:m[1] . '.'
      continue
    endif
    let l:pair = s:toml_pair(l:line)
    if empty(l:pair)
      continue
    endif
    let l:key = substitute(l:section . l:pair[0], '["'' \t]', '', 'g')
    if l:key ==# 'eda.wave_scope' && l:pair[1] =~# '^{.*}$'
      for l:scope in filter(map(split(l:pair[1][1:-2], ','), 's:toml_pair(v:val)'), '!empty(v:val)')
        call s:add_scope(l:out, substitute(l:scope[0], '["'']', '', 'g'), l:scope[1])
      endfor
    elseif l:key =~# '^eda\.wave_scope\.'
      call s:add_scope(l:out, l:key[len('eda.wave_scope.') :], l:pair[1])
    elseif l:key =~# '^eda\.' && has_key(s:project_keys, l:key[4:])
      let l:val = l:pair[1] =~# '^\d[0-9_]*$' ? str2nr(substitute(l:pair[1], '_', '', 'g')) : s:toml_value(l:pair[1])
      if type(l:val) == s:project_keys[l:key[4:]]
        let l:out[l:key[4:]] = type(l:val) == v:t_list ? map(l:val, 'cavim#eda#expand(v:val)') : l:val
      endif
    endif
  endfor
  return l:out
endfunction

function! s:add_scope(out, top, text) abort
  let l:val = s:toml_value(a:text)
  if type(l:val) == v:t_string
    let a:out.wave_scope = extend(get(a:out, 'wave_scope', {}), {a:top : l:val})
  endif
endfunction

" The keys of section of the toml ('': none), with strings, numbers, lists and 1 / 0
" for true / false.
function! cavim#eda#table(toml, section) abort
  let l:out = {}
  let l:in = 0
  for l:line in empty(a:toml) || !filereadable(a:toml) ? [] : s:toml_lines(a:toml)
    let l:m = matchlist(l:line, '^\s*\[\s*\([^][]\{-1,}\)\s*\]\s*$')
    if !empty(l:m)
      let l:in = l:m[1] ==# a:section
      continue
    endif
    let l:pair = l:in ? s:toml_pair(l:line) : []
    if !empty(l:pair)
      let l:out[l:pair[0]] = l:pair[1] =~# '^\d[0-9_]*$' ? str2nr(substitute(l:pair[1], '_', '', 'g'))
            \ : l:pair[1] ==# 'true' ? 1 : l:pair[1] ==# 'false' ? 0 : s:toml_value(l:pair[1])
    endif
  endfor
  return l:out
endfunction

" The eda options for the project of toml ('': none): its [eda] over g:cavim.eda.
function! cavim#eda#config(toml) abort
  let l:cfg = s:cfg()
  " Here and not where it is used: a $ in the project's own path is no variable.
  let l:cfg.workdir = cavim#eda#expand(get(l:cfg, 'workdir', ''))
  if empty(a:toml) || !filereadable(a:toml)
    return l:cfg
  endif
  let l:own = cavim#eda#read_eda(a:toml)
  if !empty(get(l:own, 'workdir', ''))
    let l:wd = cavim#eda#expand(l:own.workdir)
    let l:own.workdir = l:wd =~# '^/' ? l:wd : simplify(fnamemodify(a:toml, ':p:h') . '/' . l:wd)
  endif
  " One vimrc may map the tops of many projects.
  if has_key(l:own, 'wave_scope') && type(get(l:cfg, 'wave_scope', 0)) == v:t_dict
    call extend(l:own.wave_scope, l:cfg.wave_scope, 'keep')
  endif
  return extend(l:cfg, l:own)
endfunction

" Minimal reader for the [design] keys we need: vcode (string or string
" array, possibly multi-line), define (string array) and top, with those of
" the selected [profile.NAME] over them (:CvProjectSwitch).  'profiles' lists the
" names, 'profile' is the one used ('' for none), 'profile_top' its own top.
function! cavim#eda#read_design(toml, ...) abort
  let l:out = {'vcode': v:null, 'define': [], 'top': '', 'run_dir': '', 'profiles': [], 'profile': '', 'profile_top': ''}
  let l:over = {}
  let l:section = ''
  let l:name = ''
  for l:line in s:toml_lines(a:toml)
    let l:m = matchlist(l:line, '^\s*\[\s*\([^][]\{-1,}\)\s*\]\s*$')
    if !empty(l:m)
      let l:section = l:m[1]
      let l:m = matchlist(l:section, '\C^profile\s*\.\s*\(["'']\=\)\(.\{-}\)\1$')
      let l:name = empty(l:m) ? '' : l:m[2]
      if !empty(l:name) && !has_key(l:over, l:name)
        let l:over[l:name] = {}
        call add(l:out.profiles, l:name)
      endif
      continue
    endif
    if l:section !=# 'design' && empty(l:name)
      continue
    endif
    let l:m = matchlist(l:line, '\C^\s*\(vcode\|define\|top\|run_dir\)\s*=\s*\(.*\)$')
    if empty(l:m)
      continue
    endif
    let l:val = s:toml_value(l:m[2])
    if type(l:val) == v:t_none || (l:m[1] ==# 'define' && type(l:val) != v:t_list)
          \ || (l:m[1] =~# '^\%(top\|run_dir\)$' && type(l:val) != v:t_string)
      continue
    endif
    let l:into = empty(l:name) ? l:out : l:over[l:name]
    let l:into[l:m[1]] = l:val
  endfor
  call sort(l:out.profiles)
  let l:selected = a:0 ? a:1 : cavim#profile#selected(fnamemodify(a:toml, ':p:h'))
  if has_key(l:over, l:selected)
    call extend(l:out, l:over[l:selected])
    let l:out.profile = l:selected
    let l:out.profile_top = get(l:over[l:selected], 'top', '')
  endif
  return l:out
endfunction

" A TOML string or array of strings ("..." or '...'), without a comment.
function! s:toml_value(s) abort
  let l:s = a:s
  let l:items = []
  let l:pos = 0
  while 1
    let l:m = matchstrpos(l:s, '"\%([^"\\]\|\\.\)*"\|''[^'']*''', l:pos)
    if l:m[1] < 0
      break
    endif
    let l:tok = l:m[0]
    if l:tok[0] ==# "'"
      call add(l:items, l:tok[1 : -2])
    else
      call add(l:items, substitute(l:tok[1 : -2], '\\\(.\)', '\1', 'g'))
    endif
    let l:pos = l:m[2]
  endwhile
  if l:s =~# '^\s*\['
    return l:items
  endif
  return empty(l:items) ? v:null : l:items[0]
endfunction

" A line of an inline vcode with the relative paths in it, options' included,
" below root.
function! s:inline_entry(line, root) abort
  let l:Path = {p -> p =~# '^[/$]' ? p : a:root . '/' . p}
  let l:words = s:fl_words(a:line)
  let l:path = 0
  for l:i in range(len(l:words))
    let l:w = l:words[l:i]
    if l:w =~# '^/[/*]'
      break
    elseif l:w[0] ==# '#'
      " The server's comment, not one of every tool.
      call remove(l:words, l:i, -1)
      break
    elseif l:w =~# '^+incdir+'
      let l:words[l:i] = '+incdir+' . join(map(split(l:w[8:], '+'), 'l:Path(v:val)'), '+')
    elseif l:w =~# '^-[vyfF]$'
      let l:path = 1
      continue
    elseif l:path || l:w !~# '^[-+]'
      " After another option it may be its value (-timescale 1ns/1ps).
      if l:path || l:i == 0 || l:words[l:i - 1] !~# '^-'
            \ || index(cavim#config().extensions, fnamemodify(l:w, ':e')) >= 0
        let l:words[l:i] = l:Path(l:w)
      endif
    endif
    let l:path = 0
  endfor
  return join(map(l:words, 's:fl_quote(v:val)'))
endfunction

" mkdir -p.  Vim's own fails when a part of dir is made by another one at that
" moment, as the server does with .cache/lazyverilog for the first file of a
" project: each time one part more is there.
function! cavim#eda#make_dir(dir) abort
  for l:i in range(20)
    try
      return mkdir(a:dir, 'p')
    catch /^Vim\%((\a\+)\)\=:E739/
    endtry
  endfor
  return mkdir(a:dir, 'p')
endfunction

" Project for the current buffer, or for file a:1 with profile a:2 ('' is
" [design] alone):
"   {root, toml, profile, filelist, filelist_flag, defines, workdir, top}
" Errors are returned as {'error': msg}.
function! cavim#eda#project(...) abort
  let l:cfg = cavim#eda#config('')
  let l:path = a:0 ? a:1 : expand('%:p')
  let l:p = {'defines': [], 'profile': ''}
  if !empty(get(l:cfg, 'filelist', ''))
    let l:p.filelist = fnamemodify(cavim#eda#expand(l:cfg.filelist), ':p')
    let l:p.root = fnamemodify(l:p.filelist, ':h')
    let l:p.toml = ''
  else
    let l:toml = cavim#eda#find_toml(l:path)
    if empty(l:toml)
      return {'error': 'no cavim.toml: :cvprojectnew writes one (or set g:cavim.eda.filelist); none above ' . l:path}
    endif
    let l:p.toml = l:toml
    let l:p.root = fnamemodify(l:toml, ':h')
    let l:cfg = cavim#eda#config(l:toml)
    let l:d = call('cavim#eda#read_design', [l:toml] + a:000[1:1])
    let l:p.defines = l:d.define
    let l:p.profile = l:d.profile
    if type(l:d.vcode) == v:t_string
      let l:f = cavim#eda#expand(l:d.vcode)
      let l:p.filelist = l:f =~# '^/' ? l:f : l:p.root . '/' . l:f
    elseif type(l:d.vcode) == v:t_list
      " Inline filelist: write it out (paths stay relative to the toml dir,
      " and the tools run there).
      let l:p.inline = l:d.vcode
    else
      return {'error': l:toml . ': [design] vcode is not set'}
    endif
  endif
  " Not [design].top, which is for the editor's own elaboration: the tools' run
  " often has a testbench above it.
  let l:p.top = exists('l:d') && !empty(l:d.profile_top) ? l:d.profile_top : get(l:cfg, 'top', '')
  let l:wd = get(l:cfg, 'workdir', '')
  let l:p.workdir = empty(l:wd) ? l:p.root . '/.cache/lazyverilog/eda' : fnamemodify(l:wd, ':p:s?/$??')
  if !empty(l:p.profile)
    " Compiled with other files and macros: not on top of another profile's.
    let l:p.workdir .= '/profile-' . substitute(l:p.profile, '[^A-Za-z0-9_.-]', '_', 'g')
  endif
  call cavim#eda#make_dir(l:p.workdir)
  if has_key(l:p, 'inline')
    let l:p.filelist = l:p.workdir . '/vcode.f'
    call writefile(map(copy(l:p.inline), 's:inline_entry(v:val, l:p.root)'), l:p.filelist)
  endif
  " -F: entries relative to the filelist (how the server reads it);
  " -f: relative to the tool's working directory.
  let l:p.filelist_flag = get(l:cfg, 'filelist_flag', '-F')
  " [design] run_dir: the tools run there, and read the -f paths from there.
  if exists('l:d') && !empty(l:d.run_dir)
    let l:r = cavim#eda#expand(l:d.run_dir)
    let l:p.run_dir = simplify(l:r =~# '^/' ? l:r : l:p.root . '/' . l:r)
    let l:p.filelist_flag = '-f'
    call mkdir(l:p.run_dir, 'p')
  endif
  return l:p
endfunction

" ---------------------------------------------------------------------------
" Before a run (review item A3): the tools read the files on disk, so
" unsaved project buffers -- also ones in no window, e.g. after a Connect
" across levels -- would make the run disagree with what is on screen.
" ---------------------------------------------------------------------------

" What project p reads: {'files': {path: 1}, 'dirs': [incdir/-y dirs]}.
" Filelist entries are resolved like the tools do (-F: relative to the .f,
" -f: to the project root); nested -f/-F are followed.
function! cavim#eda#project_files(p) abort
  let l:out = {'files': {}, 'dirs': [], 'limit': get(a:p, 'limit', 0), 'sources': 0}
  for l:f in [get(a:p, 'toml', ''), get(a:p, 'filelist', '')]
    if !empty(l:f)
      let l:out.files[fnamemodify(l:f, ':p')] = 1
    endif
  endfor
  if !empty(get(a:p, 'filelist', ''))
    call s:read_filelist(a:p.filelist, get(a:p, 'filelist_flag', '-F') ==# '-F'
          \ ? fnamemodify(a:p.filelist, ':h') : get(a:p, 'run_dir', a:p.root), get(a:p, 'run_dir', a:p.root), l:out, 0)
  endif
  return l:out
endfunction

" The same, read once per tool run: before it for the unsaved buffers, then
" for the run's record.
function! s:files_of(p) abort
  if !has_key(a:p, 'read')
    let a:p.read = cavim#eda#project_files(a:p)
    for l:f in get(a:p, 'constraints', [])
      let a:p.read.files[l:f] = 1
    endfor
  endif
  return a:p.read
endfunction

" Where SpyGlass and Verdi run, for the relative paths in the filelist.
function! cavim#eda#cwd(p) abort
  return has_key(a:p, 'run_dir') ? a:p.run_dir
        \ : a:p.filelist_flag ==# '-F' ? fnamemodify(a:p.filelist, ':h') : a:p.root
endfunction

" The words of a filelist line; "a b.sv" is one, as in VCS and in the server.
function! s:fl_words(line) abort
  if stridx(a:line, '"') < 0
    return split(a:line)
  endif
  let l:words = []
  let l:at = 0
  while l:at >= 0
    let [l:word, l:from, l:at] = matchstrpos(a:line, '"[^"]*"\ze\%(\s\|$\)\|\S\+', l:at)
    if l:at >= 0
      call add(l:words, l:word =~# '^".*"$' ? l:word[1:-2] : l:word)
    endif
  endwhile
  return l:words
endfunction

function! s:fl_quote(path) abort
  return a:path =~# '\s' ? '"' . a:path . '"' : a:path
endfunction

function! s:fl_path(word, base) abort
  let l:w = cavim#eda#expand(a:word)
  return fnamemodify(l:w =~# '^/' ? l:w : a:base . '/' . l:w, ':p')
endfunction

" The files of an entry, which may be a pattern (rtl/*.sv).  As in the server,
" the directory it is relative to is none, whatever its name, and an entry
" that matches nothing is taken as written (top[0].sv).
function! s:fl_files(word, base) abort
  let l:path = s:fl_path(a:word, a:base)
  let l:w = cavim#eda#expand(a:word)
  if l:w !~# '[*?[]' || l:w =~# '[`{'']' || filereadable(l:path)
    return [l:path]
  endif
  let l:found = glob(l:w =~# '^/' ? l:w : cavim#eda#glob_dir(a:base) . '/' . l:w, 1, 1)
  call filter(l:found, '!isdirectory(v:val)')
  return empty(l:found) ? [l:path] : map(l:found, 'fnamemodify(v:val, ":p")')
endfunction

function! s:read_filelist(file, base, root, out, depth) abort
  if a:depth > 8 || !filereadable(a:file)
    return
  endif
  let l:words = []
  let l:comment = 0
  for l:line in readfile(a:file)
    " /* ... */, over lines too; only at the start of a word: rtl/*/x.sv is a glob.
    if l:comment
      let l:end = matchend(l:line, '\*/')
      if l:end < 0
        continue
      endif
      let l:line = l:line[l:end :]
    endif
    let l:line = substitute(l:line, '//.*$\|^\s*#.*$\|\%(^\|\s\)\zs/\*.\{-}\*/', ' ', 'g')
    let l:start = match(l:line, '\%(^\|\s\)\zs/\*')
    let l:comment = l:start >= 0
    let l:words += s:fl_words(l:comment ? strpart(l:line, 0, l:start) : l:line)
  endfor
  let l:i = 0
  while l:i < len(l:words)
    if has_key(a:out, 'more')
      return
    endif
    let l:w = l:words[l:i]
    let l:next = l:i + 1 < len(l:words) ? l:words[l:i + 1] : ''
    if l:w ==# '-f' || l:w ==# '-F'
      let l:nested = s:fl_path(l:next, a:base)
      let a:out.files[l:nested] = 1
      call s:read_filelist(l:nested, l:w ==# '-F' ? fnamemodify(l:nested, ':h') : a:root,
            \ a:root, a:out, a:depth + 1)
      let l:i += 2
      continue
    elseif l:w ==# '-y'
      call add(a:out.dirs, s:fl_path(l:next, a:base))
      let l:i += 2
      continue
    elseif l:w =~# '^+incdir+'
      for l:d in split(l:w[8:], '+')
        call add(a:out.dirs, s:fl_path(l:d, a:base))
      endfor
    elseif l:w ==# '-v' || l:w !~# '^[-+]'
      for l:path in l:w ==# '-v' ? [s:fl_path(l:next, a:base)] : s:fl_files(l:w, a:base)
        if a:out.limit && l:path =~? '\.s\=v$' && !has_key(a:out.files, l:path)
          if a:out.sources == a:out.limit
            let a:out.more = 1
            return
          endif
          let a:out.sources += 1
        endif
        let a:out.files[l:path] = 1
      endfor
      let l:i += l:w ==# '-v'
    endif
    let l:i += 1
  endwhile
endfunction

" :CvProjectAdd [file]: the file into the filelist of the selected profile, behind
" the last one of its directory (a package before the files that are none) and
" written like that one ($RTL/a.sv).  The first file of a directory goes to those
" of the directory above it, else to the end; as an absolute path only when it is
" outside the project, or the list is written that way.  A file that is not on disk
" is refused.
function! cavim#eda#add_file(arg) abort
  let l:file = fnamemodify(empty(a:arg) ? expand('%') : expandcmd(a:arg), ':p')
  let l:name = fnamemodify(l:file, ':~:.')
  if l:file !~? '\.\%(sv\|v\)$'
    call cavim#ui#error('CvProjectAdd: ' . (empty(a:arg) ? 'the window shows no .sv or .v file' : l:name . ' is no .sv or .v file'))
    return 0
  endif
  let l:p = cavim#eda#project(l:file)
  if has_key(l:p, 'error') || has_key(l:p, 'inline')
    call cavim#ui#error('CvProjectAdd: ' . get(l:p, 'error', 'the files are listed in ' . cavim#eda#toml_name(get(l:p, 'toml', '')) . ' itself ([design] vcode): add it there'))
    return 0
  endif
  if has_key(cavim#eda#project_files(l:p).files, l:file)
    call cavim#ui#echo('CvProjectAdd: ' . l:name . ' is in the filelist already', 'None')
    return 0
  endif
  " A filelist with a file that is not there stops every tool that reads it.
  if !filereadable(l:file)
    call cavim#ui#error('CvProjectAdd: ' . (!empty(getftype(l:file)) ? l:name . ' is no file that can be read'
          \ : !bufloaded(l:file) ? l:name . ' is not on disk'
          \ : isdirectory(fnamemodify(l:file, ':h')) ? 'save the file with :w first, it is not on disk: ' . l:name
          \ : 'make the directory ' . fnamemodify(l:name, ':h') . ' and save the file with :w first'))
    return 0
  endif
  let l:top = [l:p.filelist, cavim#eda#cwd(l:p)]
  let l:best = s:place_for(l:top[0], l:top[1], get(l:p, 'run_dir', l:p.root), l:file, 0)
  if empty(l:best)
    let l:best = s:place_near(l:p, l:top, l:file)
  endif
  let l:best.text = matchstr(l:best.text, '^\s*') . s:fl_quote(trim(l:best.text))
  let l:list = l:best.list
  if getbufvar(bufnr('^' . fnameescape(l:list) . '$'), '&modified') is 1
    call cavim#ui#error('CvProjectAdd: ' . fnamemodify(l:list, ':~:.') . ' has unsaved changes; save it first')
    return 0
  endif
  let l:lines = filereadable(l:list) ? readfile(l:list, 'b') : []
  if !empty(l:lines) && l:lines[-1] ==# ''
    call remove(l:lines, -1)
  endif
  call insert(l:lines, l:best.text . (match(l:lines, '\r$') >= 0 ? "\r" : ''), min([l:best.lnum, len(l:lines)]))
  try
    call writefile(l:lines + [''], l:list, 'b')
  catch
    call cavim#ui#error('CvProjectAdd: cannot write ' . fnamemodify(l:list, ':~:.'))
    return 0
  endtry
  call s:reread(l:list)
  call cavim#index#invalidate()
  call cavim#preproc#filelist(l:list)
  call cavim#ui#echo(printf('CvProjectAdd: %s added to %s, line %d', trim(l:best.text), fnamemodify(l:list, ':~:.'),
        \ min([l:best.lnum, len(l:lines)]) + 1)
        \ . (l:best.text =~# '"' ? '; only VCS reads a path with a blank, SpyGlass and Verdi do not' : ''), 'None')
  return 1
endfunction

" Where file goes in the filelist list, or one that it reads: behind the last
" entry of the same directory.  {} when there is none.
function! s:place_for(list, base, root, file, depth) abort
  let l:found = {}
  if a:depth > 8 || !filereadable(a:list)
    return l:found
  endif
  let l:package = a:file =~? '_pkg\.\w\+$'
  let l:lnum = 0
  for l:line in readfile(a:list)
    let l:lnum += 1
    let l:words = s:fl_words(substitute(l:line, '//.*$\|^\s*#.*$', '', ''))
    if len(l:words) == 2 && l:words[0] =~? '^-f$'
      let l:nested = s:fl_path(l:words[1], a:base)
      let l:in = s:place_for(l:nested, l:words[0] ==# '-F' ? fnamemodify(l:nested, ':h') : a:root, a:root, a:file, a:depth + 1)
      let l:found = empty(l:in) ? l:found : l:in
    elseif len(l:words) == 1 && l:words[0] !~# '^[-+]\|[*?[]' && fnamemodify(s:fl_path(l:words[0], a:base), ':h') ==# fnamemodify(a:file, ':h')
      if l:package && l:words[0] !~? '_pkg\.\w\+$'
        return empty(l:found) ? {'list': a:list, 'lnum': l:lnum - 1, 'text': s:beside(l:line, l:words[0], a:file)} : l:found
      endif
      let l:found = {'list': a:list, 'lnum': l:lnum, 'text': s:beside(l:line, l:words[0], a:file)}
    endif
  endfor
  return l:found
endfunction

" The buffer that shows file (without changes of its own) gets its new text.  With
" 'autoread' off :checktime would ask, below a :silent that hides the question.
function! s:reread(file) abort
  let l:bnr = bufnr('^' . fnameescape(a:file) . '$')
  if !bufloaded(l:bnr)
    return
  endif
  let l:auto = &g:autoread
  let l:own = getbufvar(l:bnr, '&autoread')
  call setbufvar(l:bnr, '&autoread', 1)
  try
    silent execute 'checktime' l:bnr
  finally
    call setbufvar(l:bnr, '&autoread', l:own == l:auto ? -1 : l:own)
  endtry
endfunction

" The files named one a line in list and the lists of the project it reads:
" [{'list', 'lnum', 'word', 'path'}].
function! s:entries(list, base, root, project, depth) abort
  let l:out = []
  if a:depth > 8 || !filereadable(a:list)
    return l:out
  endif
  let l:lnum = 0
  for l:line in readfile(a:list)
    let l:lnum += 1
    let l:words = s:fl_words(substitute(l:line, '//.*$\|^\s*#.*$', '', ''))
    if len(l:words) == 2 && l:words[0] =~? '^-f$'
      let l:nested = s:fl_path(l:words[1], a:base)
      if stridx(l:nested, a:project . '/') == 0
        call extend(l:out, s:entries(l:nested, l:words[0] ==# '-F' ? fnamemodify(l:nested, ':h') : a:root, a:root, a:project, a:depth + 1))
      endif
    elseif len(l:words) == 1 && l:words[0] !~# '^[-+]\|[*?[]'
      call add(l:out, {'list': a:list, 'lnum': l:lnum, 'word': l:words[0], 'path': simplify(s:fl_path(l:words[0], a:base))})
    endif
  endfor
  return l:out
endfunction

" Where the first file of a directory goes in the filelist top ([file, base]).
function! s:place_near(p, top, file) abort
  let [l:list, l:base] = a:top
  let l:entries = s:entries(l:list, l:base, get(a:p, 'run_dir', a:p.root), a:p.root, 0)
  let l:near = []
  let l:dir = fnamemodify(a:file, ':h')
  while empty(l:near) && stridx(l:dir, a:p.root . '/') == 0
    let l:near = filter(copy(l:entries), 'stridx(v:val.path, l:dir . "/") == 0')
    if empty(l:near)
      let l:dir = fnamemodify(l:dir, ':h')
    endif
  endwhile
  if !empty(l:near)
    " The files of the directory above are what uses the new one: before the last
    " of them that follow each other.
    let l:at = len(l:near) - 1
    let l:own = map(copy(l:near), 'fnamemodify(v:val.path, ":h") ==# l:dir')
    let l:i = len(l:own) - 1 - index(reverse(copy(l:own)), 1)
    if index(l:own, 1) >= 0
      while l:i > 0 && l:own[l:i - 1]
        let l:i -= 1
      endwhile
      let l:at = l:i > 0 ? l:i - 1 : l:at
    endif
    let l:like = l:near[l:at]
    " Its text up to l:dir: $RTL/gpio/gpio.sv of rtl/gpio, for rtl: $RTL/.
    let l:head = split(l:like.word, '/', 1)[:-2]
    for l:i in range(len(split(fnamemodify(l:like.path, ':h')[len(l:dir) :], '/')))
      if !empty(l:head) && l:head[-1] !~# '^\%(\.\{,2}\|.*\$.*\|\~.*\)$'
        call remove(l:head, -1)
      else
        call add(l:head, '..')
      endif
    endfor
    return {'list': l:like.list, 'lnum': l:like.lnum, 'text': join(l:head + [a:file[len(l:dir) + 1 :]], '/')}
  endif
  let l:text = a:file
  if stridx(a:file, l:base . '/') == 0
    let l:text = a:file[len(l:base) + 1 :]
  elseif stridx(a:file, a:p.root . '/') == 0 && stridx(l:base, a:p.root . '/') == 0
        \ && 2 * len(filter(copy(l:entries), 'v:val.word !~# "^[/$~]"')) > len(l:entries)
    let l:text = repeat('../', len(split(l:base[len(a:p.root) :], '/'))) . a:file[len(a:p.root) + 1 :]
  endif
  return {'list': l:list, 'lnum': filereadable(l:list) ? len(readfile(l:list)) : 0, 'text': l:text}
endfunction

" The entry line with file in the place of its own.
function! s:beside(line, word, file) abort
  return matchstr(a:line, '^\s*') . matchstr(a:word, '^.*/') . fnamemodify(a:file, ':t')
endfunction

" Modified buffers project p reads (filelist files, include directories,
" its toml and .f): [{'bufnr', 'name', 'shown'}].  Buffers of other
" projects are left out (never saved on their behalf).
function! cavim#eda#unsaved(p) abort
  let l:pf = s:files_of(a:p)
  let l:out = []
  for l:b in getbufinfo({'bufmodified': 1})
    if empty(l:b.name) || !empty(getbufvar(l:b.bufnr, '&buftype'))
      continue
    endif
    let l:name = fnamemodify(l:b.name, ':p')
    let l:mine = has_key(l:pf.files, l:name)
    for l:d in l:pf.dirs
      if !l:mine && stridx(l:name, substitute(l:d, '/\=$', '/', '')) == 0
        let l:mine = 1
      endif
    endfor
    if l:mine
      call add(l:out, {'bufnr': l:b.bufnr, 'name': l:name, 'shown': !empty(l:b.windows)})
    endif
  endfor
  return sort(l:out, {a, b -> a.name ==# b.name ? 0 : (a.name <# b.name ? -1 : 1)})
endfunction

" Names as the tools take them: module, library.cell, or several of these with
" blanks, commas or + between them.  '' leaves it to the tool.
function! cavim#eda#valid_top(top) abort
  let l:name = '[A-Za-z_][A-Za-z0-9_$]*'
  let l:cell = l:name . '\%(\.' . l:name . '\)*'
  return empty(a:top) || a:top =~# '^ *' . l:cell . '\%([ ,+]\+' . l:cell . '\)* *$'
endfunction

" The tops the words of a command name with -top; '' when they name none.
function! s:given_top(words) abort
  let l:words = a:words
  return join(filter(copy(l:words), 'v:key > 0 && l:words[v:key - 1] ==# "-top"'))
endfunction

" Ask about unsaved project buffers before tool runs on the files on disk.
" Returns 1 to go on (saved, or on the disk versions), 0 to stop.
" A top that is no name of a module stops it first.
" eda.save_before_run: 'ask' (default), 'save', 'disk'.  a:1: the arguments of
" the command, which may name the top.
function! cavim#eda#precheck(tool, p, ...) abort
  if !cavim#eda#valid_top(get(a:p, 'top', ''))
    call cavim#ui#error(a:tool . ': not started, top is not the name of a module: ' . strtrans(a:p.top)
          \ . ' (top in ' . cavim#eda#toml_name(get(a:p, 'toml', '')) . ', or eda.top)')
    return 0
  endif
  let l:dirty = cavim#eda#unsaved(a:p)
  let s:last_precheck = {'tool': a:tool, 'unsaved': map(copy(l:dirty), 'v:val.name'), 'choice': 'none'}
  if empty(l:dirty)
    return 1
  endif
  let l:mode = get(s:cfg(), 'save_before_run', 'ask')
  if l:mode !=# 'save' && l:mode !=# 'disk'
    let l:top = s:given_top(split(a:0 ? a:1 : ''))
    let l:top = empty(l:top) ? get(a:p, 'top', '') : l:top
    let l:lines = [a:tool . ': ' . len(l:dirty) . ' project file(s) have unsaved changes', '',
          \ '  project   ' . fnamemodify(a:p.root, ':~'),
          \ '  top       ' . (empty(l:top) ? '(the tool finds it)' : l:top),
          \ '  filelist  ' . fnamemodify(get(a:p, 'filelist', ''), ':~:.')
          \   . (empty(get(a:p, 'profile', '')) ? '' : '   (profile ' . a:p.profile . ')'),
          \ '  config    ' . (empty(get(a:p, 'toml', '')) ? '(eda.filelist)' : fnamemodify(a:p.toml, ':~:.')),
          \ '', 'Unsaved:']
    for l:d in l:dirty
      call add(l:lines, '  ' . fnamemodify(l:d.name, ':~:.') . (l:d.shown ? '' : '   (in no window)'))
    endfor
    call cavim#ui#preview(a:tool . ': unsaved project files', l:lines)
    let l:idx = cavim#ui#select(['Save them and run', 'Run on the files on disk (unsaved changes left out)',
          \ 'Cancel'], a:tool . ': ' . len(l:dirty) . ' unsaved project file(s):')
    call cavim#ui#close_preview()
    let l:mode = l:idx == 0 ? 'save' : (l:idx == 1 ? 'disk' : 'cancel')
  endif
  let s:last_precheck.choice = l:mode
  if l:mode ==# 'cancel'
    call cavim#ui#echo(a:tool . ': cancelled, nothing run or saved', 'None')
    return 0
  endif
  if l:mode ==# 'disk'
    call cavim#ui#warn(a:tool . ': runs on the files on disk; not in it: '
          \ . join(map(copy(l:dirty), 'fnamemodify(v:val.name, ":~:.")'), ', '))
    return 1
  endif
  let l:saved = []
  let l:failed = []
  for l:d in l:dirty
    if getbufvar(l:d.bufnr, '&readonly') || (filereadable(l:d.name) && !filewritable(l:d.name))
      let l:err = 'read-only'
    else
      let l:err = cavim#lsp#write_buffer(l:d.bufnr)
    endif
    if empty(l:err)
      call add(l:saved, l:d.name)
    else
      call add(l:failed, [l:d.name, l:err])
    endif
  endfor
  if !empty(l:saved) && has_key(a:p, 'read')
    " One of them may be the filelist.
    call remove(a:p, 'read')
  endif
  let s:last_precheck.saved = l:saved
  let s:last_precheck.failed = l:failed
  if !empty(l:failed)
    call cavim#ui#error(a:tool . ' not started; could not save:'
          \ . join(map(copy(l:failed), '"\n  " . fnamemodify(v:val[0], ":~:.") . ": " . v:val[1]'), '')
          \ . (empty(l:saved) ? '' : "\nSaved: " . join(map(copy(l:saved), 'fnamemodify(v:val, ":~:.")'), ', ')))
    return 0
  endif
  call cavim#ui#echo(a:tool . ': saved ' . join(map(copy(l:saved), 'fnamemodify(v:val, ":t")'), ', '), 'None')
  return 1
endfunction

let s:last_precheck = {}

" What the last pre-run check found and did (tests).
function! cavim#eda#last_precheck() abort
  return s:last_precheck
endfunction

" ---------------------------------------------------------------------------
" Jobs
" ---------------------------------------------------------------------------

" A run asked to stop (:CvStop) may take a moment to exit; it no longer
" holds the tool, so a new run can start at once (the old one's answer is
" then dropped as superseded).
function! s:busy(tool) abort
  return cavim#eda#running(a:tool) && !get(s:jobs[a:tool], 'stopped', 0)
endfunction

function! cavim#eda#running(tool) abort
  return has_key(s:jobs, a:tool) && has_key(s:jobs[a:tool], 'job') && job_status(s:jobs[a:tool].job) ==# 'run'
endfunction

" ---------------------------------------------------------------------------
" Runs (review item A4): every start gets its own directory
"   <workdir>/<tool>/runs/<id>/  run.json, stdout.log, the tool's log/report
" with the time, configuration, command, file versions and exit status, so
" a run that writes no log can never show an older run's errors, and the
" answer of a run that was replaced (stopped, restarted) is not shown.
" ---------------------------------------------------------------------------

let s:run_seq = 0

function! s:new_run(tool, p) abort
  let s:run_seq += 1
  let l:id = strftime('%Y%m%d-%H%M%S') . printf('-%d-%d', getpid(), s:run_seq)
  let l:dir = a:p.workdir . '/' . tolower(a:tool) . '/runs/' . l:id
  call mkdir(l:dir, 'p')
  let l:files = {}
  for l:f in sort(keys(s:files_of(a:p).files))
    let l:files[l:f] = filereadable(l:f)
          \ ? {'mtime': getftime(l:f), 'size': getfsize(l:f), 'sha256': sha256(join(readfile(l:f, 'b'), "\n"))}
          \ : {'missing': 1}
  endfor
  call writefile([a:p.workdir . '/' . tolower(a:tool) . '/runs/' . l:id], a:p.workdir . '/' . tolower(a:tool) . '/last-run')
  return {'id': l:id, 'dir': l:dir, 'stdout': l:dir . '/stdout.log', 'config': {'root': a:p.root, 'toml': get(a:p, 'toml', ''),
        \ 'filelist': get(a:p, 'filelist', ''), 'filelist_flag': get(a:p, 'filelist_flag', ''),
        \ 'profile': get(a:p, 'profile', ''), 'top': get(a:p, 'top', ''), 'defines': get(a:p, 'defines', [])}, 'files': l:files}
endfunction

function! s:write_run(ctx) abort
  let l:meta = {'id': a:ctx.id, 'tool': a:ctx.tool, 'start': strftime('%Y-%m-%d %H:%M:%S', a:ctx.start),
        \ 'end': has_key(a:ctx, 'end') ? strftime('%Y-%m-%d %H:%M:%S', a:ctx.end) : '',
        \ 'cmd': a:ctx.cmd, 'cwd': a:ctx.cwd, 'config': a:ctx.run.config, 'files': a:ctx.run.files,
        \ 'status': get(a:ctx, 'status', v:null), 'state': get(a:ctx, 'state', ''),
        \ 'stdout': a:ctx.log, 'summary': get(a:ctx, 'summary', '')}
  call writefile([json_encode(l:meta)], a:ctx.run.dir . '/run.json')
endfunction

" Directory of the last run of tool in project p ('' when none).
function! cavim#eda#last_run_dir(tool, p) abort
  let l:f = a:p.workdir . '/' . tolower(a:tool) . '/last-run'
  return filereadable(l:f) ? get(readfile(l:f), 0, '') : ''
endfunction

function! s:is_current(ctx) abort
  return get(s:jobs, a:ctx.tool, {}) is a:ctx
endfunction

" Whether job_start() failed.  A job that is 'dead' at the first look did run:
" a tool without a license is through that fast on a busy machine.
function! cavim#eda#not_started(job) abort
  return job_status(a:job) ==# 'fail'
endfunction

" Start cmd (list) in cwd for run (from s:new_run); stdout+stderr go to the
" run's stdout.log.  on_done(ctx) runs once the job has exited, unless a
" newer run of the tool started meanwhile.
function! s:start(tool, cmd, cwd, run, on_done) abort
  let l:ctx = {'tool': a:tool, 'on_done': a:on_done, 'start': localtime(), 'cmd': a:cmd,
        \ 'cwd': a:cwd, 'log': a:run.dir . '/stdout.log', 'run': a:run, 'id': a:run.id,
        \ 'state': 'running'}
  let l:why = ''
  if !executable(a:cmd[0])
    let l:why = a:cmd[0] . ' not found in PATH (source the EDA setup before starting gvim)'
  else
    let l:ctx.job = job_start(a:cmd, {
          \ 'cwd': a:cwd,
          \ 'in_io': 'null',
          \ 'out_io': 'file', 'out_name': l:ctx.log,
          \ 'err_io': 'out',
          \ 'exit_cb': function('s:on_exit', [l:ctx]),
          \ })
    if cavim#eda#not_started(l:ctx.job)
      let l:why = 'failed to start ' . a:cmd[0]
    endif
  endif
  let s:jobs[a:tool] = l:ctx
  if !empty(l:why)
    " The list must not keep showing an older run's results as if current.
    call extend(l:ctx, {'state': 'not started', 'status': -1, 'done': 1, 'reported': 1, 'end': localtime(),
          \ 'summary': a:tool . ' run ' . l:ctx.id . ' not started: ' . l:why})
    call setqflist([], ' ', cavim#qf#report(a:tool, a:tool . ' run ' . l:ctx.id,
          \ [{'text': l:ctx.summary, 'type': 'E'}]))
    call s:write_run(l:ctx)
    call cavim#ui#error(l:ctx.summary)
    return 0
  endif
  call s:write_run(l:ctx)
  call cavim#ui#notify(a:tool . ' runs in the background, log ' . fnamemodify(l:ctx.log, ':~:.'))
  return 1
endfunction

function! s:on_exit(ctx, job, status) abort
  let a:ctx.status = a:status
  let a:ctx.done = 1
  let a:ctx.end = localtime()
  " Let Vim drain the job's output into the log before parsing.
  call timer_start(50, {-> s:finish(a:ctx)})
endfunction

function! s:finish(ctx) abort
  if !s:is_current(a:ctx)
    " A newer run of this tool started (after :CvStop or a restart): this
    " one's results would be stale; they stay in its run directory only.
    let a:ctx.state = 'superseded'
    let a:ctx.reported = 1
    call s:write_run(a:ctx)
    return
  endif
  if get(a:ctx, 'stopped', 0)
    let a:ctx.state = 'stopped'
    let a:ctx.summary = a:ctx.tool . ' run ' . a:ctx.id . ' stopped (:CvStop); output: ' . a:ctx.log
    call setqflist([], ' ', cavim#qf#report(a:ctx.tool, a:ctx.tool . ' run ' . a:ctx.id,
          \ [{'text': a:ctx.summary, 'type': 'W'}]))
    let a:ctx.reported = 1
  else
    let a:ctx.state = 'finished'
    call a:ctx.on_done(a:ctx)
  endif
  call s:write_run(a:ctx)
endfunction

" Quickfix entries for a run that left no log/report: this run's own output
" (never an older run's), or a line saying it printed nothing.
function! s:no_log_items(ctx, what) abort
  let l:out = filereadable(a:ctx.log) ? readfile(a:ctx.log) : []
  let l:head = {'type': 'E', 'text': a:ctx.tool . ' run ' . a:ctx.id . ' exited ' . a:ctx.status
        \ . ' without ' . a:what . (empty(l:out) ? ' and printed nothing' : '; its output:')}
  let l:items = [l:head]
  for l:i in range(min([len(l:out), 200]))
    call add(l:items, {'filename': a:ctx.log, 'lnum': l:i + 1, 'text': l:out[l:i], 'type': ''})
  endfor
  return l:items
endfunction

" Block until tool finished (tests); returns its exit status or -1.
function! cavim#eda#wait(tool, timeout_ms) abort
  let l:waited = 0
  while l:waited < a:timeout_ms
    if has_key(s:jobs, a:tool) && get(s:jobs[a:tool], 'reported', 0)
      return s:jobs[a:tool].status
    endif
    sleep 100m
    let l:waited += 100
  endwhile
  return -1
endfunction

" :CvStop {tool}, in any case.
function! cavim#eda#stop(tool) abort
  let l:tool = get({'vcs': 'VCS', 'spyglass': 'SpyGlass', 'verdi': 'Verdi'}, tolower(trim(a:tool)), '')
  if empty(l:tool)
    call cavim#ui#warn('CvStop: unknown tool ' . a:tool . ' (VCS, SpyGlass or Verdi)')
  elseif l:tool ==# 'Verdi' && cavim#verdi#running()
    call cavim#verdi#close()
    call cavim#ui#echo('Verdi: closing', 'None')
  elseif cavim#eda#running(l:tool)
    let s:jobs[l:tool].stopped = 1
    call job_stop(s:jobs[l:tool].job)
    call cavim#ui#echo(l:tool . ': stopped', 'None')
  else
    call cavim#ui#echo(l:tool . ': not running', 'None')
  endif
endfunction

function! cavim#eda#job_info(tool) abort
  return get(s:jobs, a:tool, {})
endfunction

" ---------------------------------------------------------------------------
" Quickfix
" ---------------------------------------------------------------------------

" Fill quickfix with items and report the counts.  hide_info: leave Info
" items out of the list (still counted; SpyGlass, review item 48).  a:4: items
" to put first, not counted.
function! s:show(title, items, ...) abort
  let l:note = a:0 ? a:1 : ''
  let l:hide_info = a:0 > 1 ? a:2 : 0
  let l:e = len(filter(copy(a:items), 'v:val.type ==# "E"'))
  let l:w = len(filter(copy(a:items), 'v:val.type ==# "W"'))
  let l:i = len(filter(copy(a:items), 'v:val.type ==# "I"'))
  let l:items = l:hide_info ? filter(copy(a:items), 'v:val.type !=# "I"') : a:items
  " What stops the compile first: behind the warnings nobody sees it.
  let l:items = filter(copy(l:items), 'v:val.type ==# "E"') + filter(copy(l:items), 'v:val.type !=# "E"')
  let l:items = (a:0 > 3 ? a:4 : []) + l:items
  let l:run = a:0 > 2 ? a:3 : {}
  let l:title = a:title . (has_key(l:run, 'id') ? ' run ' . l:run.id : '')
  call setqflist([], ' ', cavim#qf#report(a:title, l:title, l:items, get(l:run, 'files', {})))
  call s:detail_autocmds()
  let l:msg = printf('%s: %d error(s), %d warning(s), %d info%s%s', a:title, l:e, l:w, l:i,
        \ l:hide_info && l:i > 0 ? ' (hidden; eda.spyglass_show_info = 1 lists them)' : '', l:note)
  if !empty(l:items) && get(s:cfg(), 'open_quickfix', 1)
    call s:open_list(0)
  endif
  " (Red only for a failure, or a report that is not complete.)
  " (Room for the command in l:note: what there is none of can go.)
  call cavim#ui#notify(l:msg, l:e > 0 ? 'ErrorMsg' : l:note =~# '^ (' ? 'WarningMsg' : 'None',
        \ substitute(l:msg, ', 0 \%(warning(s)\|info\)', '', 'g'))
  let s:last_summary = l:msg
  return l:msg
endfunction

" Open the quickfix window for the list just filled and stay in this one.
" Vim refuses to split while a popup terminal (fzf) or the command-line
" window has the focus: then as soon as it is closed.
let s:open_timer = 0
function! s:open_list(timer) abort
  if s:open_timer != a:timer
    call timer_stop(s:open_timer)
  endif
  let s:open_timer = 0
  if index(['popup', 'command', 'autocmd'], win_gettype()) >= 0
    let s:open_timer = timer_start(200, function('s:open_list'))
    return
  endif
  let l:win = win_getid()
  call cavim#qf#open()
  call win_gotoid(l:win)
endfunction

" " (exit N)" for a run that failed.
function! s:exit_note(status) abort
  return type(a:status) == v:t_number && a:status != 0 ? ' (exit ' . a:status . ')' : ''
endfunction

" ---------------------------------------------------------------------------
" Full message text (review item 47): the quickfix line is shortened; the
" whole VCS message is in the item's user_data and shows in a popup above
" the quickfix window while the cursor is on that line, or with
" :CvEdaDetail for the current entry.
" ---------------------------------------------------------------------------

let s:popup = 0
let s:last_summary = ''

" The counts line of the last list shown (tests; :messages does not keep it).
function! cavim#eda#last_summary() abort
  return s:last_summary
endfunction

function! s:detail_autocmds() abort
  augroup cavim_eda_detail
    autocmd!
    autocmd CursorMoved,BufWinEnter * if &buftype ==# 'quickfix' | call cavim#eda#qf_detail() | endif
    " (BufLeave: another file is opened in the window of the list.)
    autocmd WinLeave,BufLeave * if &buftype ==# 'quickfix' | call cavim#eda#close_detail() | endif
  augroup END
endfunction

function! cavim#eda#close_detail() abort
  if s:popup > 0
    call popup_close(s:popup)
    let s:popup = 0
  endif
endfunction

" Lines of the full message of quickfix entry idx (0: the current one).
function! cavim#eda#detail_lines(idx) abort
  let l:idx = a:idx > 0 ? a:idx : getqflist({'idx': 0}).idx
  let l:it = get(getqflist({'idx': l:idx, 'items': 0}).items, 0, {})
  let l:ud = get(l:it, 'user_data', '')
  return type(l:ud) == v:t_dict ? get(l:ud, 'cv_detail', []) : []
endfunction

function! s:open_popup(lines, opts) abort
  call cavim#eda#close_detail()
  let s:popup = popup_create(a:lines, extend({'border': [], 'padding': [0, 1, 0, 1],
        \ 'title': ' full message ', 'highlight': 'Normal', 'wrap': 1,
        \ 'maxwidth': max([20, &columns - 6])}, a:opts))
  return s:popup
endfunction

" In the quickfix window (not a location list): show the full text of the
" entry under the cursor just above the window.  (A location list filled after its
" window was closed enters its buffer in a window of Vim's own: nothing would close
" a popup made there.)
function! cavim#eda#qf_detail() abort
  call cavim#eda#close_detail()
  if win_gettype() !=# 'quickfix' || cavim#qf#visible() || !get(s:cfg(), 'detail_popup', 1) || get(getwininfo(win_getid())[0], 'loclist', 0)
    return 0
  endif
  let l:lines = cavim#eda#detail_lines(line('.'))
  if empty(l:lines)
    return 0
  endif
  let [l:row, l:col] = win_screenpos(0)
  return s:open_popup(l:lines, {'pos': 'botleft', 'line': max([1, l:row - 1]), 'col': l:col,
        \ 'maxheight': max([3, l:row - 3])})
endfunction

" :CvEdaDetail -- the full text of the current quickfix entry.
function! cavim#eda#detail() abort
  let l:lines = cavim#eda#detail_lines(0)
  if empty(l:lines)
    call cavim#ui#warn('CvEdaDetail: the current quickfix entry has no full VCS message')
    return 0
  endif
  return s:open_popup(l:lines, {'pos': 'center', 'moved': 'any', 'close': 'click'})
endfunction

function! s:abs(path, base) abort
  if empty(a:path)
    return ''
  endif
  let l:p = cavim#eda#expand(a:path)
  return fnamemodify(l:p =~# '^/' ? l:p : a:base . '/' . l:p, ':p')
endfunction

" ---------------------------------------------------------------------------
" VCS
" ---------------------------------------------------------------------------

" Parse a VCS compile/elaboration log (vcs -l).  Messages look like
"   Error-[IND] Identifier not declared
"   m_leaf.sv, 5
"     Identifier 'x' has not been declared yet. ...
" or carry the location inside the text:
"   Error-[SE] Syntax error
"     Following verilog source has syntax error :
"     "m_syn.sv", 6: token is 'endmodule'
" Relative paths are resolved against base (the directory VCS ran in), or
" left as written when it is empty.
function! cavim#eda#parse_vcs_log(lines, base) abort
  let l:head = '\C^\(Error\|Warning\|Lint\|Note\|Info\)-\[\([^]]\+\)\]\s*\(.*\)$'
  let l:types = {'Error': 'E', 'Warning': 'W', 'Lint': 'W', 'Note': 'I', 'Info': 'I'}
  let l:items = []
  let l:n = len(a:lines)
  let l:i = 0
  while l:i < l:n
    let l:m = matchlist(a:lines[l:i], l:head)
    if empty(l:m)
      let l:i += 1
      continue
    endif
    let l:block = []
    let l:j = l:i + 1
    while l:j < l:n && a:lines[l:j] !~# '^\s*$' && a:lines[l:j] !~# l:head
      call add(l:block, a:lines[l:j])
      let l:j += 1
    endwhile
    let l:file = ''
    let l:lnum = 0
    let l:loc = matchlist(get(l:block, 0, ''), '^\(\S.\{-}\), \(\d\+\)\s*$')
    if !empty(l:loc)
      let [l:file, l:lnum] = [l:loc[1], str2nr(l:loc[2])]
      call remove(l:block, 0)
    else
      for l:b in l:block
        let l:loc = matchlist(l:b, '"\([^"]\+\)",\s*\(\d\+\)')
        if !empty(l:loc)
          let [l:file, l:lnum] = [l:loc[1], str2nr(l:loc[2])]
          break
        endif
      endfor
    endif
    let l:key = l:m[2] ==# 'URMI' ? s:unresolved(l:block) : ''
    if empty(l:key)
      let l:key = cavim#eda#vcs_key(l:block)
    endif
    if l:m[2] ==# 'SE' && l:key =~# '^Following verilog source has syntax error'
      " No token: the file ended.
      let l:key = 'the file ends inside a block (endmodule, end, ) or ; missing?)'
    endif
    let l:text = '[' . l:m[2] . '] ' . l:m[3] . (empty(l:key) ? '' : ': ' . l:key)
    let l:item = {'type': l:types[l:m[1]], 'text': l:text, 'lnum': l:lnum,
          \ 'user_data': {'cv_detail': a:lines[l:i : l:j - 1]}}
    if !empty(l:file)
      let l:item.filename = empty(a:base) ? l:file : s:abs(l:file, a:base)
    endif
    call add(l:items, l:item)
    let l:i = l:j
  endwhile
  return l:items
endfunction

" "module instance" of an Error-[URMI], which names them only in the source it
" copies: "foo #(.W(8)) u0( .a (a));", " foo g[0].u_g( .a (a));".
function! s:unresolved(block) abort
  let l:name = '\%(\\\S\+\|\h[^ (#]*\)'
  let l:code = matchstr(get(filter(copy(a:block), 'v:val =~# "^\\s*\""'), 0, ''), '"\s*\zs.*')
  let l:module = matchstr(l:code, '^' . l:name)
  let l:rest = trim(strpart(l:code, len(l:module)))
  if l:rest =~# '^#\s*('
    " Past the parameters: up to the ) that closes them.
    let l:depth = 0
    let l:end = -1
    while 1
      let l:end = match(l:rest, '[()]', l:end + 1)
      let l:depth += l:end < 0 ? 0 : l:rest[l:end] ==# '(' ? 1 : -1
      if l:end < 0 || l:depth == 0
        break
      endif
    endwhile
    let l:rest = l:end < 0 ? '' : trim(strpart(l:rest, l:end + 1))
  endif
  return trim(l:module . ' ' . matchstr(l:rest, '^' . l:name))
endfunction

" The key sentence of a VCS message body (the lines after "file, line"),
" without the source code VCS copies into it (review item 47):
"   [TFIPC-L] Too few instance port connections: input port 'i_hold' is not connected.
" Sentences naming something in '...' win, then "...", then ones with a
" number; "Source info: x" alone names the subject of messages like Lint-[UI].
" Samples: testdata/eda_logs_kinds.
let s:vcs_fields = '\%(Source [Ii]nfo\|Expression\|Module instance\|Liblist\|Config rule\|The expression is from\)'
function! cavim#eda#vcs_key(block) abort
  let l:prose = []
  for l:l in a:block
    let l:t = trim(l:l)
    " A line of copied source: "..." or scope, "...".
    if l:t =~# '^\%(\w\+, \)\="[^"]*"$'
      continue
    endif
    call add(l:prose, l:t)
  endfor
  let l:all = join(filter(l:prose, '!empty(v:val)'), ' ')
  let l:info = matchstr(l:all, '\C\<Source [Ii]nfo:\s*\zs.\{-}\ze\s*\%(' . s:vcs_fields . ':\|$\)')
  " Cut labelled fields (source code) out; each runs to the next label.
  let l:all = substitute(l:all, '\C\s*\<' . s:vcs_fields . '\>:\=.\{-}\ze\%(\s\+' . s:vcs_fields . '\>\|$\)', '', 'g')
  let l:sentences = []
  for l:s in split(l:all, '\C\%([.:,]\)\@<=\s\+\ze\%(\u\|\l\+ port\>\|"[^"]\+",\s*\d\+:\)')
    let l:s = trim(l:s)
    " "file", 3: token is ...  -> the text after the location; a location in
    " the middle ("declared at "f.sv", 1: logic x;") is followed by code.
    if l:s =~# '^"[^"]\+",\s*\d\+:'
      let l:s = trim(matchstr(l:s, '^"[^"]\+",\s*\d\+:\zs.*'))
    elseif l:s =~# '"[^"]\+",\s*\d\+:'
      continue
    endif
    " A file reference without code after it: "leaf.sv", 1 -> leaf.sv:1.
    let l:s = substitute(l:s, '\C"\([^"]\+\.s\=vh\=\)",\s*\(\d\+\)', '\1:\2', 'g')
    if !empty(l:s)
      call add(l:sentences, l:s)
    endif
  endfor
  for l:pat in ["'[^']\\+'", '"[^"]\+"', '\d']
    let l:hit = filter(copy(l:sentences), 'v:val =~# l:pat')
    if !empty(l:hit)
      return s:clip(substitute(join(l:hit, ' '), '\s*[:,]$', '', ''))
    endif
  endfor
  if l:info =~# '^[A-Za-z_][A-Za-z0-9_$.]*\%(\[[^]]*\]\)*$'
    return l:info
  endif
  return s:clip(substitute(get(l:sentences, 0, ''), '\s*[:,]$', '', ''))
endfunction

function! s:clip(s) abort
  return strchars(a:s) > 200 ? strcharpart(a:s, 0, 199) . '…' : a:s
endfunction

" a:1: directory for vcs.log (a run's directory; default <workdir>/vcs).
function! cavim#eda#vcs_command(p, extra, ...) abort
  let l:cfg = cavim#eda#config(get(a:p, 'toml', ''))
  let l:out = a:p.workdir . '/vcs'
  let l:logdir = a:0 && !empty(a:1) ? a:1 : l:out
  let l:cmd = [get(l:cfg, 'vcs', 'vcs')] + get(l:cfg, 'vcs_args', ['-full64', '-sverilog', '+lint=all,noNS'])
  let l:cmd += [a:p.filelist_flag, a:p.filelist]
  for l:d in a:p.defines
    call add(l:cmd, '+define+' . l:d)
  endfor
  if !empty(a:p.top)
    let l:cmd += ['-top', a:p.top]
  endif
  let l:cmd += ['-Mdir=' . l:out . '/csrc', '-o', l:out . '/simv', '-l', l:logdir . '/vcs.log']
  return l:cmd + a:extra
endfunction

" :Vcs [extra args]
function! cavim#eda#vcs(args) abort
  let l:p = cavim#eda#project()
  if has_key(l:p, 'error')
    call cavim#ui#error('VCS: ' . l:p.error)
    return 0
  endif
  if s:busy('VCS')
    call cavim#ui#warn('VCS is already running (:CvStop VCS to stop it)')
    return 0
  endif
  " VCS elaborates every -top it is given, so the project's gives way to one here.
  let l:given = s:given_top(split(a:args))
  let l:own = l:p.top
  if !empty(l:given)
    let l:p.top = ''
  endif
  if !cavim#eda#precheck('VCS', l:p, a:args)
    return 0
  endif
  call mkdir(l:p.workdir . '/vcs', 'p')
  " With it VCS may skip an unchanged design, and then reports nothing.
  call delete(l:p.workdir . '/vcs/simv.daidir/.vcs.timestamp')
  let l:run = s:new_run('VCS', l:p)
  let l:cmd = cavim#eda#vcs_command(l:p, split(a:args), l:run.dir)
  if !empty(l:given)
    " (All VCS gets: eda.vcs_args may name one too.)
    call extend(l:run.config, {'top': s:given_top(l:cmd), 'replaced_top': l:own})
  endif
  let l:log = l:run.dir . '/vcs.log'
  let l:cwd = get(l:p, 'run_dir', l:p.root)
  return s:start('VCS', l:cmd, l:cwd, l:run, {ctx -> s:vcs_done(ctx, l:log, l:cwd)})
endfunction

function! s:vcs_done(ctx, log, base) abort
  let a:ctx.vcs_log = a:log
  if filereadable(a:log)
    let l:items = s:vcs_items(a:log, a:base, a:ctx.status)
  elseif a:ctx.status == 0
    let l:items = cavim#eda#parse_vcs_log(readfile(a:ctx.log), a:base)
  else
    let l:items = s:no_log_items(a:ctx, 'a log')
  endif
  " Only the compile is :vcs's; the simulation is started by hand.
  let l:dir = fnamemodify(a:log, ':h:h:h')
  let l:built = a:ctx.status == 0 && getftime(l:dir . '/simv') >= getftime(l:dir . '/last-run')
        \ && empty(filter(copy(l:items), 'v:val.type ==# "E"'))
  let l:note = s:exit_note(a:ctx.status) . s:other_top(a:ctx.run.config) . (l:built ? '; simulate: :!' . s:simulate(l:dir . '/simv', a:base, a:ctx.run.config.root)
        \ : s:top_note(l:items, a:log, a:ctx.cmd, a:ctx.run.config.toml))
  let a:ctx.summary = s:show('VCS', l:items, l:note, 0, a:ctx.run)
  let a:ctx.reported = 1
endfunction

" The top of a run that was given another one than the project has.
function! s:other_top(config) abort
  let l:own = get(a:config, 'replaced_top', '')
  return empty(l:own) || l:own ==# a:config.top ? '' : '; top ' . a:config.top
endfunction

" The command that starts simv where VCS ran: files are named from there.
function! s:simulate(simv, base, root) abort
  let l:dir = substitute(simplify(fnamemodify(a:base, ':p')), '/$', '', '')
  if resolve(l:dir) ==# getcwd()
    return s:shell_word(s:from_here(a:simv, a:root))
  endif
  " Behind a link, .. is another directory.
  return 'cd ' . s:shell_word(s:from_here(l:dir, a:root)) . ' && '
        \ . s:shell_word(resolve(l:dir) ==# l:dir ? s:relative(l:dir, a:simv) : a:simv)
endfunction

" path as a command typed in Vim names it: from the current directory when both
" are in the project, else from / (also when the shell came here through a link).
function! s:from_here(path, root) abort
  let l:here = getcwd()
  let l:path = simplify(a:path)
  let l:linked = $PWD !=# l:here && resolve($PWD) ==# l:here
  return stridx(l:here . '/', a:root . '/') == 0 && stridx(l:path . '/', a:root . '/') == 0 && !l:linked
        \ ? s:relative(l:here, l:path) : fnamemodify(l:path, ':.')
endfunction

" The absolute path to as seen from directory from.
function! s:relative(from, to) abort
  let l:above = a:from
  let l:up = ''
  while stridx(a:to . '/', l:above . '/') != 0
    let l:above = substitute(fnamemodify(l:above, ':h'), '/$', '', '')
    let l:up .= '../'
  endwhile
  return substitute(l:up . a:to[len(l:above) + 1 :], '/$', '', '')
endfunction

" One word of a :! command; as it is when nothing in it is special there.
function! s:shell_word(path) abort
  return a:path =~# '^[[:alnum:]_./+@:=-]\+$' ? a:path : shellescape(a:path, 1)
endfunction

" Without a top VCS elaborates every module that nothing instantiates, those of a
" library too.  Said when an error came that late and [design] has a top; '' else.
function! s:top_note(items, log, cmd, toml) abort
  let l:note = cavim#eda#no_top(a:cmd, a:toml)
  return !empty(l:note) && filereadable(a:log)
        \ && indexof(a:items, 'v:val.type ==# "E" && v:val.text =~# "^\\["') >= 0
        \ && match(readfile(a:log), '^Top Level Modules:') >= 0 ? '; ' . l:note : ''
endfunction

" What to say when the command cmd of VCS or Verdi names no top although [design]
" has one; ''.
function! cavim#eda#no_top(cmd, toml) abort
  return index(a:cmd, '-top') < 0 && !empty(a:toml) && filereadable(a:toml) && !empty(cavim#eda#read_design(a:toml).top)
        \ ? 'no top given: top = "..." in [eda] of ' . cavim#eda#toml_name(a:toml) : ''
endfunction

" Without a license VCS says so on stdout only; its log ends after the banner.
function! s:no_license(stdout, log, status) abort
  let l:out = filereadable(a:stdout) ? readfile(a:stdout) : []
  let l:rows = filter(range(len(l:out)), 'l:out[v:val] =~# "\\S" && index(a:log, l:out[v:val]) < 0 && l:out[v:val] !~# "^CPU time"')
  let l:why = filter(copy(l:rows), 'l:out[v:val] =~? "\\<licen[sc]e\\>" && l:out[v:val] =~? "\\<\\%(cannot\\|failed\\|unable\\|invalid\\|expired\\|error\\)\\>"')
  if empty(l:why)
    return []
  endif
  return [{'type': 'E', 'filename': a:stdout, 'lnum': l:why[0] + 1, 'text': 'VCS got no license (exit ' . a:status . '): ' . trim(l:out[l:why[0]])}]
        \ + map(l:rows, '{"type": "", "filename": a:stdout, "lnum": v:val + 1, "text": l:out[v:val]}')
endfunction

" The messages of log.  A run can fail without an Error-[...]: a C model that
" does not compile, the link step, a licence.  Then what the C compiler and
" the linker say, and the end of the log.
function! s:vcs_items(log, base, status) abort
  let l:lines = readfile(a:log)
  let l:items = cavim#eda#parse_vcs_log(l:lines, a:base)
  let l:same = match(l:lines, '\C^The design hasn''t changed and need not be recompiled')
  if l:same >= 0 && empty(l:items)
    return [{'type': 'W', 'filename': a:log, 'lnum': l:same + 1, 'text': 'VCS did not compile: nothing changed since its last run, so it reports nothing. '
          \ . trim(join(map(l:lines[l:same + 1 : l:same + 2], 'trim(v:val)')))}]
  endif
  if empty(s:exit_note(a:status)) || !empty(filter(copy(l:items), 'v:val.type ==# "E"'))
    return l:items
  endif
  let l:unlicensed = s:no_license(fnamemodify(a:log, ':h') . '/stdout.log', l:lines, a:status)
  if !empty(l:unlicensed)
    return l:items + l:unlicensed
  endif
  let l:out = [{'type': 'E', 'filename': a:log, 'lnum': len(l:lines), 'text': 'VCS exited ' . a:status
        \ . ' without an Error-[...] message; ' . (empty(l:lines) ? 'its log is empty' : 'the end of its log is below')}]
  for l:i in range(len(l:lines))
    let l:text = l:lines[l:i]
    let l:m = matchlist(l:text, '\C^\(\S.\{-}\):\(\d\+\):\%(\d\+:\)\=\s*\(\%(\%(fatal \)\=error\|\%(致命\)\=错误\)\s*[:：].*\)$')
    if empty(l:m) && l:text !~# 'undefined reference to\|cannot find -l\|multiple definition of'
      continue
    endif
    if l:text =~# '\s\\$'
      " VCS wraps its log at 80 columns.
      let l:text = substitute(l:text, '\s*\\$', ' ', '') . get(l:lines, l:i + 1, '')
    endif
    call add(l:out, empty(l:m) ? {'type': 'E', 'filename': a:log, 'lnum': l:i + 1, 'text': l:text}
          \ : {'type': 'E', 'filename': s:abs(l:m[1], a:base), 'lnum': str2nr(l:m[2]),
          \   'text': strpart(l:text, stridx(l:lines[l:i], l:m[3]))})
  endfor
  for l:i in range(max([0, len(l:lines) - 30]), len(l:lines) - 1)
    call add(l:out, {'type': '', 'filename': a:log, 'lnum': l:i + 1, 'text': l:lines[l:i]})
  endfor
  return l:items + l:out
endfunction

" Only a report found through last-run can inherit that run's input versions.
function! s:metadata(dir, tool) abort
  if empty(a:dir) || !filereadable(a:dir . '/run.json') | return {} | endif
  try
    let l:m = json_decode(join(readfile(a:dir . '/run.json'), "\n"))
    if l:m.tool ==# a:tool && l:m.id ==# fnamemodify(a:dir, ':t')
          \ && type(l:m.files) == v:t_dict && type(l:m.config.root) == v:t_string
      return l:m
    endif
  catch /^Vim/
    " A truncated or older manifest must not prevent opening the log.
  endtry
  return {}
endfunction

" Path of the log or report the user typed.  One that is there is taken as it
" is: expand() would run what stands between backticks in it.
function! s:given_file(name) abort
  return fnamemodify(empty(getftype(a:name)) ? expand(a:name) : a:name, ':p')
endfunction

" :VcsLog [file]  — load an existing VCS log (default: the last :Vcs run).
function! cavim#eda#vcs_log(file) abort
  let l:f = a:file
  if empty(l:f)
    let l:p = cavim#eda#project()
    if has_key(l:p, 'error')
      call cavim#ui#error('VcsLog: ' . l:p.error)
      return 0
    endif
    let l:dir = cavim#eda#last_run_dir('VCS', l:p)
    let l:f = empty(l:dir) ? l:p.workdir . '/vcs/vcs.log' : l:dir . '/vcs.log'
  endif
  let l:f = empty(a:file) ? l:f : s:given_file(a:file)
  if !filereadable(l:f)
    call cavim#ui#error('VcsLog: cannot read ' . l:f)
    return 0
  endif
  " A log from a company flow: paths are relative to where VCS ran, which is
  " usually the log's directory or its parent; prefer the one that resolves.
  let l:run = exists('l:dir') ? s:metadata(l:dir, 'VCS') : {}
  let l:base = empty(l:run) ? get(s:cfg(), 'log_base', '') : get(l:run, 'cwd', l:run.config.root)
  if empty(l:base)
    let l:base = s:guess_base(readfile(l:f), fnamemodify(l:f, ':h'))
  endif
  let l:status = get(l:run, 'status', 0)
  let l:items = s:vcs_items(l:f, l:base, l:status)
  let l:note = empty(l:run) || empty(s:exit_note(l:status)) ? '' : s:top_note(l:items, l:f, get(l:run, 'cmd', []), l:run.config.toml)
  call s:show('VCS', l:items, s:exit_note(l:status) . (empty(l:run) ? '' : s:other_top(l:run.config)) . l:note, 0, l:run)
  return 1
endfunction

function! s:guess_base(lines, dir) abort
  let l:cands = [getcwd(), a:dir, fnamemodify(a:dir, ':h')]
  let l:p = cavim#eda#project()
  if !has_key(l:p, 'error')
    let l:cands = (has_key(l:p, 'run_dir') ? [l:p.run_dir] : []) + [l:p.root] + l:cands
  endif
  let l:seen = {}
  for l:it in cavim#eda#parse_vcs_log(a:lines, '')
    let l:rel = get(l:it, 'filename', '')
    " A library's absolute path says nothing about the directory.
    if empty(l:rel) || l:rel =~# '^/' || has_key(l:seen, l:rel)
      continue
    endif
    let l:seen[l:rel] = 1
    for l:c in l:cands
      if filereadable(l:c . '/' . l:rel)
        return l:c
      endif
    endfor
  endfor
  return a:dir
endfunction

" ---------------------------------------------------------------------------
" SpyGlass
" ---------------------------------------------------------------------------

" Parse a SpyGlass moresimple.rpt.  Each table has its own header
"   ID   Rule   Alias   Severity   File   Line   Wt   Message
" with fixed-width columns (Alias may be blank), so fields are cut at the
" header's column positions.  Files are relative to the report's
" "Working Directory" header (or base).
function! cavim#eda#parse_moresimple(lines, base) abort
  let l:base = a:base
  for l:l in a:lines[: 40]
    let l:m = matchlist(l:l, '\C^#\s*Working Directory:\s*\(\S.*\)$')
    if !empty(l:m)
      let l:base = trim(l:m[1])
      break
    endif
  endfor
  let l:fatal = 0
  let l:cols = {}
  let l:items = []
  for l:l in a:lines
    if l:l =~# '^ID\s\+Rule\s'
      let l:cols = {}
      for l:name in ['ID', 'Rule', 'Alias', 'Severity', 'File', 'Line', 'Wt', 'Message']
        let l:cols[l:name] = match(l:l, '\C\<' . l:name . '\>')
      endfor
      continue
    endif
    if l:l =~# '^#\{5,}\s.*\S\s\+#\{5,}\s*$'
      " The title of a group of tables.
      let l:fatal = l:l =~# '\<FATAL MESSAGES\>'
    endif
    " The IDs are hexadecimal: [9], [A], [16A].
    if empty(l:cols) || l:l !~# '^\[\x\+\]'
      continue
    endif
    let l:f = {}
    let l:names = ['ID', 'Rule', 'Alias', 'Severity', 'File', 'Line', 'Wt', 'Message']
    for l:k in range(len(l:names))
      let l:start = l:cols[l:names[l:k]]
      if l:start < 0
        let l:f[l:names[l:k]] = ''
        continue
      endif
      let l:end = l:k + 1 < len(l:names) ? l:cols[l:names[l:k + 1]] : -1
      let l:f[l:names[l:k]] = trim(l:end < 0 ? strpart(l:l, l:start) : strpart(l:l, l:start, l:end - l:start))
    endfor
    let l:item = {'type': l:fatal || l:f.Severity =~# '^\%(Fatal\|Syntax\|\a*Error\)$' ? 'E' : l:f.Severity ==# 'Info' ? 'I' : 'W',
          \ 'user_data': {'cv_original': [l:l]},
          \ 'text': '[' . l:f.Rule . '] ' . l:f.Message,
          \ 'lnum': str2nr(l:f.Line)}
    if !empty(l:f.File)
      let l:item.filename = s:abs(l:f.File, l:base)
    endif
    call add(l:items, l:item)
  endfor
  return l:items
endfunction

" One entry for the bits of a signal: messages at the same place that differ in
" one index only, wherever it stands in them ("'q[3]' ... at flop 'mem[0][3]'").
" "q[0..19]" stands for them.
function! s:merge_bits(items) abort
  let l:out = []
  let l:groups = {}
  for l:item in a:items
    let l:idx = []
    let l:frame = substitute(l:item.text, '\[\zs\d\+\ze\]', '\=add(l:idx, submatch(0)) is 0 ? "" : ""', 'g')
    if empty(l:idx)
      call add(l:out, l:item)
      continue
    endif
    let l:key = string([l:item.type, get(l:item, 'filename', ''), l:item.lnum, l:frame])
    let l:groups[l:key] = get(l:groups, l:key, [])
    let l:mine = {}
    for l:g in l:groups[l:key]
      let l:diff = filter(range(len(l:idx)), 'l:idx[v:val] !=# l:g.idx[v:val]')
      if (l:diff == l:g.diff || empty(l:g.diff)) && !empty(l:diff)
            \ && len(uniq(map(copy(l:diff), 'l:idx[v:val]'))) == 1 && len(uniq(map(copy(l:diff), 'l:g.idx[v:val]'))) == 1
        let l:mine = l:g
        break
      endif
    endfor
    if empty(l:mine)
      let l:new = {'item': copy(l:item), 'idx': l:idx, 'diff': [], 'bits': [], 'orig': [], 'frame': split(l:frame, '\[\zs\ze\]', 1)}
      call add(l:groups[l:key], l:new)
      call add(l:out, l:new.item)
      let l:new.orig += get(get(l:item, 'user_data', {}), 'cv_original', [])
      continue
    endif
    if empty(l:mine.diff)
      let l:mine.diff = l:diff
      let l:mine.bits = [str2nr(l:mine.idx[l:diff[0]])]
    endif
    let l:mine.bits += [str2nr(l:idx[l:diff[0]])]
    let l:mine.orig += get(get(l:item, 'user_data', {}), 'cv_original', [])
    let l:mine.item.user_data = extend(copy(get(l:mine.item, 'user_data', {})), {'cv_original': l:mine.orig})
    let l:mine.item.text = s:with_bits(l:mine)
  endfor
  return l:out
endfunction

function! s:with_bits(group) abort
  let l:bits = sort(copy(a:group.bits), 'n')
  let l:shown = l:bits[-1] - l:bits[0] + 1 == len(l:bits) ? l:bits[0] . '..' . l:bits[-1] : join(l:bits, ',')
  let l:text = a:group.frame[0]
  for l:i in range(len(a:group.idx))
    let l:text .= (index(a:group.diff, l:i) >= 0 ? l:shown : a:group.idx[l:i]) . a:group.frame[l:i + 1]
  endfor
  return l:text
endfunction

" Say so when the report counts more messages than were read from it.
function! s:unread_note(lines, items) abort
  let l:n = str2nr(matchstr(get(a:lines, match(a:lines, '\C^#\s*Number of Reported Messages\s*:'), ''), ':\s*\zs\d\+'))
  return l:n > len(a:items) ? printf(' (the report counts %d messages, %d could be read)', l:n, len(a:items)) : ''
endfunction

function! s:show_report(report, base, status, run) abort
  let l:lines = readfile(a:report)
  let l:items = cavim#eda#parse_moresimple(l:lines, a:base)
  let l:stop = s:stopped_early(get(a:run, 'stdout', ''))
  return s:show('SpyGlass', s:merge_bits(l:items), s:unread_note(l:lines, l:items) . s:exit_note(a:status)
        \ . (empty(l:stop) ? '' : '; ' . matchstr(l:stop[0].text, 'stopped at a \w\+ error') . ', the rules were not checked'),
        \ !get(s:cfg(), 'spyglass_show_info', 0), a:run, l:stop)
endfunction

" With an error in the source SpyGlass runs no rule, which only its output says:
" "SpyGlass Exit Code 6 (Rule-checking terminated due to FATAL errors - ...)".
function! s:stopped_early(log) abort
  let l:out = filereadable(a:log) ? readfile(a:log) : []
  let l:at = match(l:out, '\CRule-checking terminated')
  return l:at < 0 ? [] : [{'type': 'E', 'filename': a:log, 'lnum': l:at + 1, 'text': 'SpyGlass stopped at a '
        \ . (l:out[l:at] =~? 'syntax' ? 'syntax' : 'fatal') . ' error: no rule was checked. '
        \ . 'Correct the errors below; take a testbench among these files out of the filelist, SpyGlass checks the design'}]
endfunction

" a:1: directory for the prj and SpyGlass's project work directory (a run's
" directory; default <workdir>/spyglass).
function! cavim#eda#spyglass_project(p, goal, ...) abort
  let l:cfg = cavim#eda#config(get(a:p, 'toml', ''))
  let l:dir = a:0 && !empty(a:1) ? a:1 : a:p.workdir . '/spyglass'
  call mkdir(l:dir, 'p')
  let l:prj = [
        \ 'read_file -type sourcelist ' . s:tcl_name(a:p.filelist),
        \ 'set_option enableSV09 yes',
        \ 'set_option language_mode mixed',
        \ 'set_option projectwdir ' . s:tcl_name(l:dir),
        \ ]
  if !empty(a:p.top)
    call add(l:prj, 'set_option top ' . join(map(split(a:p.top), 's:tcl_name(v:val)')))
  endif
  for l:d in a:p.defines
    call add(l:prj, 'set_option define ' . cavim#eda#tcl_word(l:d))
  endfor
  let l:own = get(l:cfg, 'spyglass_prj', [])
  " A memory of more bits than SpyGlass's own 4096 is a black box: a FIFO of wide
  " words gets no lint at all.  A CDC goal takes many times as long with more.
  if a:goal !~# '^[cr]dc/' && get(l:cfg, 'spyglass_mthresh', 0) > 0 && match(l:own, '^\s*set_option\s\+mthresh\>') < 0
    call add(l:prj, 'set_option mthresh ' . l:cfg.spyglass_mthresh)
  endif
  let l:prj += l:own + map(s:constraints(a:p.root, l:own), {_, f -> 'read_file -type ' . fnamemodify(f, ':e') . ' ' . s:tcl_name(f)})
  call add(l:prj, 'current_goal ' . a:goal)
  let l:file = l:dir . '/cavim.prj'
  call writefile(l:prj, l:file)
  return l:file
endfunction

" The top for SpyGlass.  [eda] top is what is simulated, often a testbench, so
" [design].top goes before it, but not before the top of the selected profile.
function! cavim#eda#design_top(p) abort
  if empty(get(a:p, 'toml', ''))
    return a:p.top
  endif
  let l:d = cavim#eda#read_design(a:p.toml)
  return !empty(l:d.top) && (empty(a:p.top) || has_key(cavim#eda#read_eda(a:p.toml), 'top')) ? l:d.top : a:p.top
endfunction

" The clocks and waivers beside cavim.toml, when eda.spyglass_prj names
" none of that type.
function! s:constraints(root, own) abort
  let l:files = []
  for l:ext in ['sgdc', 'awl']
    if match(a:own, '-type\s\+' . l:ext . '\>') < 0
      let l:files += glob(cavim#eda#glob_dir(a:root) . '/*.' . l:ext, 0, 1)
    endif
  endfor
  return l:files
endfunction

let s:goals = ['lint/lint_rtl', 'lint/lint_rtl_fast', 'lint/lint_turbo_rtl', 'lint/lint_functional_rtl',
      \ 'lint/lint_abstract', 'lint/design_audit', 'cdc/cdc_setup', 'cdc/cdc_setup_check', 'cdc/clock_reset_integrity',
      \ 'cdc/cdc_verify_struct', 'cdc/cdc_verify', 'cdc/cdc_abstract', 'rdc/rdc_verify_struct', 'adv_lint/adv_lint_setup',
      \ 'adv_lint/adv_lint_struct', 'adv_lint/adv_lint_verify']
function! cavim#eda#complete_goal(lead, line, pos) abort
  return filter(copy(s:goals), 'stridx(v:val, a:lead) == 0 || stridx(split(v:val, "/")[1], a:lead) == 0')
endfunction

" CDC and RDC goals say nothing about crossings until the clocks are known.
" Without a constraint file offer one with those of the top's ports.  0: do not
" run now.
function! s:ask_clocks(p, goal) abort
  let l:own = get(cavim#eda#config(get(a:p, 'toml', '')), 'spyglass_prj', [])
  if a:goal !~# '^[cr]dc/' || match(l:own + s:constraints(a:p.root, l:own), '\<sgdc\>') >= 0
    return 1
  endif
  let l:top = a:p.top
  if empty(l:top)
    return 1
  endif
  let l:ports = get(s:module(l:top), 'ports', [])
  if empty(l:ports)
    return cavim#ui#confirm_choice('SpyGlass: no .sgdc names the clocks, and the ports of ' . l:top
          \ . ' cannot be read to draft one. Run without?', '&Run without')
  endif
  let l:lines = s:draft_sgdc(l:top, l:ports)
  if empty(l:lines)
    return 1
  endif
  let l:file = a:p.root . '/' . tolower(l:top) . '.sgdc'
  call cavim#ui#preview('SpyGlass: no clocks given', ['New file ' . fnamemodify(l:file, ':~:.') . ':', ''] + l:lines)
  let l:n = cavim#ui#confirm_choice('No .sgdc names the clocks: draft this one?',
        \ "&Draft it\n&Run without")
  call cavim#ui#close_preview()
  if l:n == 1
    call writefile(l:lines, l:file)
    call cavim#ui#open_file(l:file, 'split')
    call cavim#ui#echo('Written. Check the domains, then run :spyglass ' . a:goal . ' again')
  endif
  return l:n == 2
endfunction

" The top a:name as the server has it, also from the quickfix window; {}.
function! s:module(name) abort
  let l:bnr = cavim#lint#source()
  return get(cavim#width#query(cavim#lsp#buffer_uri(l:bnr ? l:bnr : bufnr('%')), [a:name]), a:name, {})
endfunction

function! s:draft_sgdc(top, ports) abort
  let l:c = cavim#tb#clocks(a:ports, 1)
  let [l:clocks, l:resets] = [l:c.clocks, l:c.resets]
  let l:names = map(copy(a:ports), 'v:val.name')
  if empty(l:clocks)
    return []
  endif
  return ['# Clocks and resets of ' . a:top . ' for SpyGlass, drafted from its port names.',
        \ '# Clocks of one source belong to one domain: give them the same -domain.',
        \ 'current_design ' . a:top, '']
        \ + map(l:clocks, 'printf("clock -name %s -domain %s", v:val, v:val)') + ['']
        \ + map(l:resets, 'printf("reset -name %s -value %d", v:val, !cavim#tb#active_low(v:val, l:names))')
endfunction

function! s:is_testbench(top) abort
  if a:top =~? '^tb_\|_tb$\|testbench'
    return 1
  endif
  let l:module = s:module(a:top)
  return has_key(l:module, 'ports') && empty(l:module.ports)
endfunction

" The project for a check of the design: a profile made to simulate has the
" testbench on top, of which SpyGlass checks nothing.  {} when cancelled.
function! s:design_project(p) abort
  let l:top = a:p.top
  if empty(a:p.profile) || empty(l:top)
    return a:p
  endif
  let l:design = get(cavim#eda#read_design(a:p.toml, ''), 'top', '')
  if empty(l:design) || l:design ==# l:top
    return a:p
  endif
  if !s:is_testbench(l:top)
    return a:p
  endif
  if s:is_testbench(l:design)
    let l:other = filter(copy(cavim#eda#read_design(a:p.toml).profiles), {_, name -> !empty(cavim#eda#read_design(a:p.toml, name).profile_top)
          \ && !s:is_testbench(cavim#eda#read_design(a:p.toml, name).profile_top)})
    return cavim#ui#confirm_choice(printf('SpyGlass: %s: %s and %s are testbenches. Run on %s?',
          \ empty(l:other) ? 'set a [profile.NAME] with the design on top' : 'select the design (:cvprojectswitch ' . l:other[0] . ')',
          \ l:top, l:design, l:top), '&Run on ' . l:top, 0) == 1 ? a:p : {}
  endif
  let l:n = cavim#ui#confirm_choice(printf('SpyGlass: %s, the top of profile [%s], is a testbench. Check %s of [design]?',
        \ l:top, a:p.profile, l:design), printf("&Check %s\n&Run on %s", l:design, l:top), 1)
  if l:n == 1
    return extend(cavim#eda#project(expand('%:p'), ''), {'top': l:design})
  endif
  return l:n == 2 ? a:p : {}
endfunction

" :SpyGlass [goal]
function! cavim#eda#spyglass(args) abort
  let l:p = cavim#eda#project()
  if has_key(l:p, 'error')
    call cavim#ui#error('SpyGlass: ' . l:p.error)
    return 0
  endif
  " [design].top counts here: SpyGlass checks the design, a testbench above it
  " cannot be synthesized.
  let l:p.top = cavim#eda#design_top(l:p)
  if s:busy('SpyGlass')
    call cavim#ui#warn('SpyGlass is already running (:CvStop SpyGlass to stop it)')
    return 0
  endif
  let l:p = s:design_project(l:p)
  if empty(l:p)
    call cavim#ui#echo('SpyGlass cancelled', 'None')
    return 0
  endif
  let l:own = get(cavim#eda#config(l:p.toml), 'spyglass_prj', [])
  let l:p.constraints = s:constraints(l:p.root, l:own)
        \ + filter(map(copy(l:own), 's:abs(matchstr(v:val, ''-type\s\+\%(sgdc\|awl\)\s\+\zs\S\+''), cavim#eda#cwd(l:p))'), '!empty(v:val)')
  if !cavim#eda#precheck('SpyGlass', l:p)
    return 0
  endif
  let l:goal = empty(trim(a:args)) ? get(cavim#eda#config(l:p.toml), 'spyglass_goal', 'lint/lint_rtl') : trim(a:args)
  " It goes into the project file, which is Tcl.
  if l:goal !~# '^[A-Za-z0-9_][A-Za-z0-9_./@,+-]*$'
    call cavim#ui#error('SpyGlass: not started, this is not the name of a goal: ' . strtrans(l:goal)
          \ . (empty(trim(a:args)) ? ' (spyglass_goal in ' . cavim#eda#toml_name(l:p.toml) . ', or eda.spyglass_goal)' : ''))
    return 0
  endif
  if !s:ask_clocks(l:p, l:goal)
    return 0
  endif
  call mkdir(l:p.workdir . '/spyglass', 'p')
  let l:run = s:new_run('SpyGlass', l:p)
  let l:prj = cavim#eda#spyglass_project(l:p, l:goal, l:run.dir)
  let l:cmd = [get(s:cfg(), 'spyglass', 'spyglass'), '-batch', '-project', l:prj, '-goals', l:goal]
  " SpyGlass resolves a relative sourcelist against its working directory.
  let l:cwd = cavim#eda#cwd(l:p)
  let l:new = filter(copy(s:summaries), 'empty(getftype(l:cwd . "/" . v:val))')
  return s:start('SpyGlass', l:cmd, l:cwd, l:run, {ctx -> s:tidy(l:cwd, l:new, l:run.dir) + s:spyglass_done(ctx, l:run.dir, l:cwd)})
endfunction

" SpyGlass writes these where it is started, the project's directory: those that
" were not there before the run go with its other output.
let s:summaries = ['dashboard.log', 'datasheet.log', 'goals_summary.log']
function! s:tidy(cwd, names, dir) abort
  for l:f in a:names
    if filereadable(a:cwd . '/' . l:f)
      call rename(a:cwd . '/' . l:f, a:dir . '/' . l:f)
    endif
  endfor
endfunction

function! s:newest_report(dir, since) abort
  let l:best = ''
  let l:best_t = a:since - 1
  for l:f in glob(cavim#eda#glob_dir(a:dir) . '/**/consolidated_reports/*/moresimple.rpt', 0, 1)
        \ + glob(cavim#eda#glob_dir(a:dir) . '/**/spyglass_reports/moresimple.rpt', 0, 1)
    let l:t = getftime(l:f)
    if l:t > l:best_t
      let [l:best, l:best_t] = [l:f, l:t]
    endif
  endfor
  return l:best
endfunction

function! s:spyglass_done(ctx, dir, base) abort
  " Only this run's directory: an older report can never be picked up.
  let l:rpt = s:newest_report(a:dir, 0)
  if empty(l:rpt)
    call setqflist([], ' ', cavim#qf#report('SpyGlass', 'SpyGlass run ' . a:ctx.id,
          \ s:no_log_items(a:ctx, 'a moresimple.rpt')))
    let a:ctx.summary = 'SpyGlass run ' . a:ctx.id . ': no report (exit ' . a:ctx.status . '), log: ' . a:ctx.log
    call cavim#ui#notify(a:ctx.summary, 'ErrorMsg')
  else
    let a:ctx.report = l:rpt
    let a:ctx.summary = s:show_report(l:rpt, a:base, a:ctx.status, a:ctx.run)
  endif
  let a:ctx.reported = 1
endfunction

" :SpyGlassLog [moresimple.rpt]  — load an existing report.
function! cavim#eda#spyglass_report(file) abort
  let l:f = a:file
  if empty(l:f)
    let l:p = cavim#eda#project()
    if has_key(l:p, 'error')
      call cavim#ui#error('SpyGlassLog: ' . l:p.error)
      return 0
    endif
    let l:dir = cavim#eda#last_run_dir('SpyGlass', l:p)
    let l:f = s:newest_report(empty(l:dir) ? l:p.workdir . '/spyglass' : l:dir, 0)
  endif
  let l:f = empty(a:file) ? l:f : s:given_file(a:file)
  if isdirectory(l:f)
    let l:f = s:newest_report(l:f, 0)
  endif
  if empty(l:f) || !filereadable(l:f)
    call cavim#ui#error('SpyGlassLog: no moresimple.rpt found')
    return 0
  endif
  let l:run = exists('l:dir') ? s:metadata(l:dir, 'SpyGlass') : {}
  let l:base = empty(l:run) ? fnamemodify(l:f, ':h') : get(l:run, 'cwd', l:run.config.root)
  call s:show_report(l:f, l:base, get(l:run, 'status', 0), l:run)
  return 1
endfunction

" vim: tabstop=8 shiftwidth=2 softtabstop=2 noexpandtab

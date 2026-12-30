" Project profiles (plan B5): one project, several ways to build it.
"
"   [design]                    cavim.toml
"   vcode = "sim.f"
"   [profile.syn]
"   vcode = "syn.f"             vcode, define, top: each one set here replaces
"   define = ["SYNTHESIS"]      the one of [design]
"
"   :CvProjectSwitch [name]  select a profile ('-': [design] alone; no name: menu)
"   :CvProject [name [name]]  what a profile consists of and where each part
"                      comes from; two names: what differs
"
" The choice is kept in <root>/.cache/lazyverilog/profile, not in the toml
" (that is everybody's).  The server and the lazyverilog-lint / -rtltree tools
" read it there, eda#project() for VCS, SpyGlass and Verdi.  The reports come
" from the server (lazyverilog.projectInfo), which reads the filelists.

if exists('g:autoloaded_cavim_profile')
  finish
endif
let g:autoloaded_cavim_profile = 1

function! s:file(root) abort
  return a:root . '/.cache/lazyverilog/profile'
endfunction

" The selected profile of the project at root, '' for [design] alone.
function! cavim#profile#selected(root) abort
  let l:f = s:file(a:root)
  return filereadable(l:f) ? trim(get(readfile(l:f, '', 1), 0, '')) : ''
endfunction

" The selected profile for the status line of an RTL file: it stays selected for
" weeks, and what is not below its top is not in the design.  The directory of a
" buffer's project is looked up once, and again when a cavim.toml is written.
let s:generation = 0
let s:used = {}  " by that directory: the profile this editor goes by
function! cavim#profile#status() abort
  let l:root = s:root()
  return empty(l:root) ? '' : s:used[l:root]
endfunction

function! s:root() abort
  if &filetype !~# '^\%(system\)\=verilog$' || !empty(&buftype)
    return ''
  endif
  let l:known = get(b:, 'cavim_profile', [])
  if get(l:known, 0, -1) != s:generation
    let l:toml = cavim#eda#find_toml(expand('%:p'))
    let l:known = [s:generation, empty(l:toml) ? '' : fnamemodify(l:toml, ':h')]
    let b:cavim_profile = l:known
  endif
  if !empty(l:known[1]) && !has_key(s:used, l:known[1])
    let s:used[l:known[1]] = cavim#profile#selected(l:known[1])
  endif
  return l:known[1]
endfunction

" Another editor, or a tool, may have selected another profile: this one then
" follows, as after its own :CvProjectSwitch.
function! cavim#profile#check() abort
  let l:root = s:root()
  if empty(l:root) || cavim#profile#selected(l:root) ==# s:used[l:root]
    return
  endif
  let l:toml = cavim#eda#toml_in(l:root)
  call cavim#config_changed(l:toml)
  call cavim#index#invalidate()
  call cavim#tree#profile_changed(l:toml)
  redrawstatus!
  call cavim#ui#notify('Profile is now ' . s:label(cavim#profile#selected(l:root)) . ', selected in another editor; lint, VCS, SpyGlass and Verdi use it')
endfunction

" For "nothing uses it": what the current file was looked for in, when the project
" can be built in several ways.
function! cavim#profile#where() abort
  let l:toml = cavim#eda#find_toml(expand('%:p'))
  let l:profiles = empty(l:toml) ? [] : cavim#eda#read_design(l:toml).profiles
  if empty(l:profiles)
    return ''
  endif
  let l:here = cavim#profile#selected(fnamemodify(l:toml, ':h'))
  let l:others = filter((empty(l:here) ? [] : ['-']) + l:profiles, 'v:val !=# l:here')
  return ' with ' . s:label(l:here) . (empty(l:others) ? '' : ' (:cvprojectswitch: ' . join(l:others, ', ') . ')')
endfunction

" The file toml was written, or another profile selected.
function! cavim#profile#changed(toml) abort
  let s:generation += 1
  call filter(s:used, 'v:key !=# fnamemodify(a:toml, ":h")')
endfunction

function! s:label(name) abort
  return empty(a:name) ? '[design]' : a:name
endfunction

" The project's toml, '' (with an error message) when there is none or the
" file has no [profile.*] although one is needed.
function! s:toml(what) abort
  let l:toml = cavim#eda#find_toml(expand('%:p'))
  if empty(l:toml)
    call cavim#ui#error(a:what . ': no cavim.toml above this file (:cvprojectnew writes one)')
  endif
  return l:toml
endfunction

" The cursor stays in the source: the next :CvProjectSwitch is about its project.
function! s:show(title, lines) abort
  let l:win = win_getid()
  call cavim#ui#preview(a:title, a:lines)
  call win_gotoid(l:win)
  call cavim#ui#echo(a:title . '; :pclose closes it, as q in the window (Ctrl-W j)')
endfunction

function! s:info(what, name) abort
  if !cavim#lsp#has_server()
    call cavim#ui#error(a:what . ': open an RTL file first, that starts the server (it is not running)')
    return {}
  endif
  let l:res = cavim#lsp#execute('lazyverilog.projectInfo', [cavim#lsp#buffer_uri(), a:name])
  let l:err = !l:res.ok ? l:res.error : type(l:res.result) != v:t_dict ? 'no answer (older server?)' : get(l:res.result, 'error', '')
  if !empty(l:err)
    call cavim#ui#error(a:what . ': ' . l:err)
    return {}
  endif
  return l:res.result
endfunction

function! cavim#profile#complete(arglead, cmdline, pos) abort
  let l:toml = cavim#eda#find_toml(expand('%:p'))
  let l:names = empty(l:toml) ? [] : ['-'] + cavim#eda#read_design(l:toml).profiles
  return filter(l:names, 'stridx(v:val, a:arglead) == 0')
endfunction

" '-' is [design] alone, and so is its name as the menu shows it (unless a
" profile is called design).  Returns v:null for an unknown name.
function! s:name(what, arg, profiles) abort
  if a:arg ==# '-' || (a:arg =~# '^\[\=design\]\=$' && index(a:profiles, 'design') < 0)
    return ''
  elseif index(a:profiles, a:arg) >= 0
    return a:arg
  endif
  call cavim#ui#error(a:what . ': no [profile.' . a:arg . '] in ' . cavim#eda#toml_name()
        \ . (empty(a:profiles) ? '' : ' (there are: ' . join(a:profiles, ', ') . '; - for [design] alone)'))
  return v:null
endfunction

" ---------------------------------------------------------------------------
" :CvProjectSwitch
" ---------------------------------------------------------------------------

" Write the choice down and tell who has read the old one.
function! s:select(root, toml, name) abort
  let l:file = s:file(a:root)
  silent! call mkdir(fnamemodify(l:file, ':h'), 'p')
  let l:tmp = l:file . '.' . getpid() . '.tmp'
  let l:ok = 0
  try
    let l:ok = writefile([a:name], l:tmp) == 0 && rename(l:tmp, l:file) == 0
  catch /^Vim\%((\a\+)\)\=:E48[02]:/
  endtry
  if !l:ok
    call cavim#ui#error('CvProjectSwitch: cannot write ' . l:file)
    return 0
  endif
  call cavim#config_changed(a:toml)
  call cavim#index#invalidate()
  return 1
endfunction

function! cavim#profile#command(arg) abort
  let l:toml = s:toml('CvProjectSwitch')
  if empty(l:toml)
    return 0
  endif
  let l:root = fnamemodify(l:toml, ':h')
  let l:profiles = cavim#eda#read_design(l:toml).profiles
  let l:old = cavim#profile#selected(l:root)
  if empty(l:profiles) && empty(l:old)
    call cavim#ui#error('CvProjectSwitch: ' . cavim#eda#toml_name() . ' has no [profile.NAME] section (see docs/MANUAL.md)')
    return 0
  endif
  if !empty(a:arg)
    let l:new = s:name('CvProjectSwitch', a:arg, l:profiles)
    if l:new is v:null
      return 0
    endif
  else
    let l:names = [''] + l:profiles
    let l:at = max([0, index(l:names, l:old)])
    let l:i = cavim#ui#select(map(copy(l:names), 's:label(v:val) . (v:val ==# l:old ? "  (selected)" : "")'),
          \ 'Profile of ' . fnamemodify(l:root, ':t') . ':', '%s', l:at)
    if l:i < 0
      call cavim#ui#echo('CvProjectSwitch: unchanged, ' . s:label(l:old), 'None')
      return 0
    endif
    let l:new = l:names[l:i]
  endif
  if l:new ==# l:old
    call cavim#ui#echo('CvProjectSwitch: ' . s:label(l:old) . ' is selected already', 'None')
    return 1
  endif

  " Without a server (it starts with the first RTL file: this is cavim.toml,
  " a filelist, an empty window) there is nothing to compare, but the choice can
  " be made: the server and the tools read it when they start.
  if !cavim#lsp#has_server()
    if !s:select(l:root, l:toml, l:new)
      return 0
    endif
    call cavim#ui#echo(printf('CvProjectSwitch: %s; the RTL files opened from now on, lint, VCS, SpyGlass and Verdi use it',
          \ s:label(l:new)), 'None')
    return 1
  endif

  " An old choice that is gone from the toml: the server uses [design].
  let l:from = s:info('CvProjectSwitch', index(l:profiles, l:old) >= 0 ? l:old : '')
  let l:to = empty(l:from) ? {} : s:info('CvProjectSwitch', l:new)
  if empty(l:to)
    return 0
  endif
  if empty(l:to.files) && !cavim#ui#confirm('CvProjectSwitch: ' . s:label(l:new)
        \ . ' has no source files (' . (empty(l:to.vcode) ? 'no vcode' : fnamemodify(l:to.vcode, ':~:.')) . '). Select it anyway?',
        \ "&Select\n&Cancel", 2)
    call cavim#ui#echo('CvProjectSwitch: unchanged, ' . s:label(l:old), 'None')
    return 0
  endif
  if !s:select(l:root, l:toml, l:new)
    return 0
  endif

  let l:lines = [printf('Profile of %s: %s -> %s', fnamemodify(l:root, ':~'), s:label(l:old), s:label(l:new)), '']
        \ + s:diff(l:from, l:to) + s:unknown(l:to) + s:tools(l:root, 1)
  call s:show('CvProjectSwitch: ' . s:label(l:new), l:lines)
  call cavim#tree#profile_changed(l:toml)
  call cavim#ui#echo(printf('CvProjectSwitch: %s, %d source files; lint, VCS, SpyGlass and Verdi use it from the next run',
        \ s:label(l:new), len(l:to.files)), 'None')
  return 1
endfunction

" ---------------------------------------------------------------------------
" :CvProject
" ---------------------------------------------------------------------------

function! cavim#profile#project(...) abort
  let l:toml = s:toml('CvProject')
  if empty(l:toml)
    return 0
  endif
  let l:root = fnamemodify(l:toml, ':h')
  let l:profiles = cavim#eda#read_design(l:toml).profiles
  if a:0 > 2
    call cavim#ui#error('CvProject: one profile to show, or two to compare')
    return 0
  endif
  let l:infos = []
  for l:arg in a:000
    let l:name = s:name('CvProject', l:arg, l:profiles)
    if l:name is v:null
      return 0
    endif
    call add(l:infos, s:info('CvProject', l:name))
  endfor
  if empty(l:infos)
    let l:selected = cavim#profile#selected(l:root)
    call add(l:infos, s:info('CvProject', l:selected))
  endif
  if index(l:infos, {}) >= 0
    return 0
  endif
  if len(l:infos) == 2
    let l:lines = [printf('%s: %s -> %s', fnamemodify(l:root, ':~'), s:label(l:infos[0].profile), s:label(l:infos[1].profile)), '']
          \ + s:diff(l:infos[0], l:infos[1])
  else
    let l:lines = s:report(l:infos[0]) + s:unknown(l:infos[0])
          \ + (l:infos[0].profile ==# cavim#profile#selected(l:root) ? s:tools(l:root, 0) : [])
  endif
  call s:show('Cavim project', l:lines)
  return 1
endfunction

" path as shown: relative to the project root inside it.
function! s:rel(info, path) abort
  let l:r = a:info.root . '/'
  return stridx(a:path, l:r) == 0 ? a:path[len(l:r) :] : fnamemodify(a:path, ':~')
endfunction

function! s:from(info, origin) abort
  return '   <- ' . s:rel(a:info, a:origin)
endfunction

function! s:report(info) abort
  let l:i = a:info
  let l:out = [fnamemodify(l:i.root, ':~') . ', profile ' . s:label(l:i.profile)
        \ . (l:i.profile ==# l:i.selected ? '' : ' (not selected)'),
        \ '  profiles     ' . join(map([''] + l:i.profiles, 's:label(v:val)'), ', '),
        \ '  top          ' . (empty(l:i.top) ? '(not set)' : l:i.top),
        \ '  sources      ' . len(l:i.files)]
  if !empty(l:i.warning)
    let l:out += map(split(l:i.warning, "\n"), '"  ! " . v:val')
  endif
  " As they nest: a list is indented below the one that names it.
  let l:out += ['', 'Filelists'] + (empty(l:i.filelists) ? ['  (vcode lines in ' . cavim#eda#toml_name() . ')'] : [])
  let l:depth = {}
  for l:f in l:i.filelists
    let l:d = has_key(l:depth, l:f.origin) ? l:depth[l:f.origin] + 1 : 0
    if !has_key(l:depth, l:f.path)
      let l:depth[l:f.path] = l:d
    endif
    call add(l:out, '  ' . repeat('  ', l:d) . (empty(l:f.flag) ? '' : l:f.flag . ' ') . s:rel(l:i, l:f.path)
          \ . (l:f.missing ? '   MISSING' : l:f.repeated ? '   (read above)' : ''))
  endfor
  let l:out += ['', 'Macros'] + (empty(l:i.defines) ? ['  (none)'] : [])
  for l:d in l:i.defines
    call add(l:out, '  ' . l:d.text . s:from(l:i, l:d.origin) . (l:d.unused ? '   (not used, defined above)' : ''))
  endfor
  if !empty(l:i.library_dirs)
    let l:out += ['', 'Library directories (-y)']
    for l:d in l:i.library_dirs
      call add(l:out, printf('  %s   %d files used%s', s:rel(l:i, l:d.text), l:d.used, s:from(l:i, l:d.origin)) . (l:d.missing ? '   MISSING' : ''))
    endfor
  endif
  let l:out += ['', 'Include directories'] + (empty(l:i.include_dirs) ? ['  (none)'] : [])
  for l:d in l:i.include_dirs
    call add(l:out, '  ' . s:rel(l:i, l:d.text) . s:from(l:i, l:d.origin) . (l:d.missing ? '   MISSING' : ''))
  endfor
  return l:out + ['']
endfunction

" What the server cannot vouch for in info.
function! s:unknown(info) abort
  let l:i = a:info
  let l:out = []
  for l:f in l:i.unset_variables
    call add(l:out, '  environment variable not set: ' . l:f.text . s:from(l:i, l:f.origin) . '   (set it before starting gvim)')
  endfor
  if l:i.run_dir_guessed
    call add(l:out, '  paths are relative to another directory than their filelist, guessed: ' . s:rel(l:i, l:i.run_dir))
    call add(l:out, '    [design] run_dir = "..." says where the simulator runs; :vcs and :verdi need it')
  endif
  if get(l:i, 'top_missing')
    call add(l:out, "  [design].top '" . l:i.top . "' is not a module of these sources: errors that depend on parameters are not shown")
  endif
  for l:f in filter(copy(l:i.library_dirs), 'v:val.missing')
    call add(l:out, '  library directory not found: ' . s:rel(l:i, l:f.text) . s:from(l:i, l:f.origin))
  endfor
  for l:f in filter(copy(l:i.filelists), 'v:val.missing')
    call add(l:out, '  filelist not found: ' . s:rel(l:i, l:f.path) . (empty(l:f.origin) ? '' : s:from(l:i, l:f.origin)))
  endfor
  for l:f in l:i.missing_files
    call add(l:out, '  source not found: ' . s:rel(l:i, l:f.text) . s:from(l:i, l:f.origin))
  endfor
  for l:f in filter(copy(l:i.include_dirs), 'v:val.missing')
    call add(l:out, '  include directory not found: ' . s:rel(l:i, l:f.text) . s:from(l:i, l:f.origin))
  endfor
  " No faults: only of interest when a tool complains.
  let l:notes = []
  for l:o in l:i.ignored_options
    call add(l:notes, '  option for the tools only, unknown to the editor: ' . l:o.text . s:from(l:i, l:o.origin))
  endfor
  for l:f in filter(copy(l:i.filelists), 'v:val.flag ==# "-f" && !v:val.missing')
    if empty(l:i.run_dir) && fnamemodify(l:f.path, ':h') !=# fnamemodify(l:f.origin, ':h')
      call add(l:notes, '  -f ' . s:rel(l:i, l:f.path) . ': its paths are read from where it is; if VCS does not find these files, write -F for -f in '
            \ . s:rel(l:i, l:f.origin))
    endif
  endfor
  return (empty(l:out) ? [] : ['Check'] + l:out + ['']) + (empty(l:notes) ? [] : ['Notes (no errors)'] + l:notes + [''])
endfunction

" What VCS, SpyGlass and Verdi get when it is not just the profile.
function! s:tools(root, switched) abort
  let l:p = cavim#eda#project()
  if has_key(l:p, 'error')
    return ['Tools', '  ' . l:p.error]
  endif
  let l:out = ['Tools (VCS, SpyGlass, Verdi)']
  if empty(l:p.toml)
    call add(l:out, '  ! g:cavim.eda.filelist is set: they read ' . fnamemodify(l:p.filelist, ':~') . ', whatever the profile and [eda]')
  else
    call add(l:out, '  filelist     ' . l:p.filelist_flag . ' ' . fnamemodify(l:p.filelist, ':~:.'))
  endif
  if has_key(l:p, 'run_dir')
    call add(l:out, '  run in       ' . fnamemodify(l:p.run_dir, ':~:.'))
  endif
  let l:design = cavim#eda#design_top(l:p)
  call add(l:out, '  top          ' . (empty(l:p.top) ? '(the tool finds it; top = "..." in [eda] of ' . cavim#eda#toml_name(l:p.toml) . ' names it)' : l:p.top)
        \ . (l:design ==# l:p.top ? '' : '; SpyGlass: ' . l:design))
  call add(l:out, '  output       ' . fnamemodify(l:p.workdir, ':~:.'))
  if cavim#verdi#other_profile(l:p)
    call add(l:out, '  ! the running Verdi still shows profile ' . s:label(cavim#verdi#state().profile) . '; the next :verdi asks')
  endif
  return l:out
endfunction

" ---------------------------------------------------------------------------
" Differences
" ---------------------------------------------------------------------------

function! s:list_diff(title, old, new) abort
  let l:add = filter(copy(a:new), 'index(a:old, v:val) < 0')
  let l:del = filter(copy(a:old), 'index(a:new, v:val) < 0')
  if empty(l:add) && empty(l:del)
    return []
  endif
  let l:out = [printf('%s: %d added, %d removed', a:title, len(l:add), len(l:del))]
  for [l:mark, l:items] in [['+', l:add], ['-', l:del]]
    let l:out += map(l:items[:19], '"  " . l:mark . " " . v:val')
    if len(l:items) > 20
      call add(l:out, printf('  %s ... %d more', l:mark, len(l:items) - 20))
    endif
  endfor
  return l:out
endfunction

function! s:diff(old, new) abort
  let l:out = []
  for [l:key, l:title] in [['top', 'top'], ['vcode', 'filelist']]
    if a:old[l:key] !=# a:new[l:key]
      " top is a module, not a path.
      let l:Show = {i -> empty(i[l:key]) ? '(not set)' : l:key ==# 'top' ? i.top : s:rel(i, i[l:key])}
      call add(l:out, printf('%s: %s -> %s', l:title, l:Show(a:old), l:Show(a:new)))
    endif
  endfor
  let l:Used = {info -> map(filter(copy(info.defines), '!v:val.unused'), 'v:val.text')}
  let l:out += s:list_diff('Macros', l:Used(a:old), l:Used(a:new))
  let l:out += s:list_diff('Include directories', map(copy(a:old.include_dirs), 's:rel(a:old, v:val.text)'),
        \ map(copy(a:new.include_dirs), 's:rel(a:new, v:val.text)'))
  let l:out += s:list_diff('Sources', map(copy(a:old.files), 's:rel(a:old, v:val)'), map(copy(a:new.files), 's:rel(a:new, v:val)'))
  if empty(l:out)
    let l:out = ['No difference in top, filelist, macros, include directories or sources']
          \ + (a:old.files !=# a:new.files ? ['(the sources come in another order)'] : [])
  endif
  return l:out + ['']
endfunction

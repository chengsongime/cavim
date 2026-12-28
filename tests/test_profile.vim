" Project profiles: :CvProfile lays [profile.NAME] of
" lazyverilog.toml over [design] for the server and for VCS, SpyGlass and
" Verdi alike; :CvProject shows where each part comes from.
execute 'source' fnameescape(expand('<sfile>:p:h') . '/lib.vim')
set nomore columns=200
let s:dir = TCopyFixture('profile')
let s:toml = s:dir . '/lazyverilog.toml'
let s:sel = s:dir . '/.cache/lazyverilog/profile'
let s:toml_before = readfile(s:toml)

function! s:shown() abort
  return getbufline(cavim#ui#find_buffer('CavimPreview'), 1, '$')
endfunction
function! s:has(line, what) abort
  call TTrue(index(s:shown(), a:line) >= 0, a:what . ': "' . a:line . '" in ' . string(s:shown()))
endfunction
" Widths of chip.u_leaf's ports as the server has them, waiting for a:want.
function! s:ports(want) abort
  for l:i in range(100)
    let l:u = cavim#width#query(cavim#lsp#buffer_uri(), ['chip.u_leaf'])
    let l:got = map(copy(get(get(l:u, 'chip.u_leaf', {}), 'ports', [])), 'v:val.name . ":" . get(v:val, "bits", "?")')
    if l:got == a:want
      break
    endif
    sleep 100m
  endfor
  return l:got
endfunction

" ---- the client's own reading of the toml (what the EDA tools get) --------------
let s:d = cavim#eda#read_design(s:toml)
call TEqual([s:d.vcode, s:d.define, s:d.top, s:d.profile], ['sim.f', ['SIM'], 'chip', ''], 'nothing selected: [design]')
call TEqual(s:d.profiles, ['broken', 'syn', 'unit'], 'profiles found')

execute 'edit' s:dir . '/rtl/chip.sv'
call TTrue(TWaitForServer(), 'server ready')
call TFalse(cavim#ui#status_diag() =~# '\[[a-z]', 'status line: [design] is not named')
let s:p = cavim#eda#project()
call TEqual([s:p.filelist, s:p.defines, s:p.top, s:p.workdir],
      \ [s:dir . '/sim.f', ['SIM'], '', s:dir . '/.cache/lazyverilog/eda'], 'tools: [design], its top is not forced on them')
call TEqual(s:ports(['i_data:8', 'o_data:8']), ['i_data:8', 'o_data:8'], 'editor: 8 bits, no scan port')

" ---- :CvProject ---------------------------------------------------------------------
CvProject syn
call TEqual(expand('%:t'), 'chip.sv', 'the cursor stays in the source')
call TEqual(cavim#profile#selected(s:dir), '', 'looking at a profile does not select it')
call TMatch(s:shown()[0], 'profile syn (not selected)$', 'title')
call TMatch(execute('1messages'), '; :pclose closes it, as q in the window (Ctrl-W j)$', 'how to close it')
pclose
call TEqual(bufwinid(cavim#ui#find_buffer('CavimPreview')), -1, ':pclose does')
CvProject syn
call s:has('  syn.f', 'filelist')
call s:has('    -F ip/ip.f', 'nested filelist, indented')
call s:has('  WIDTH=16   <- lazyverilog.toml', 'macro of the profile')
call s:has('  WIDTH=4   <- syn.f   (not used, defined above)', 'macro that loses')
call s:has('  FAST   <- syn.f', 'macro of the filelist')
call s:has('  ip/inc   <- ip/ip.f', 'include directory of the nested list')
call s:has('  include directory not found: noinc   <- syn.f', 'missing include directory')
call s:has('  source not found: rtl/lost.sv   <- syn.f', 'missing source')
call s:has('  library directory not found: lib   <- syn.f', 'missing -y directory')
call s:has('  option for the tools only, unknown to the editor: -sverilog   <- syn.f', 'option the editor ignores')
call TTrue(index(s:shown(), 'Check') < match(s:shown(), '^  source not found') && match(s:shown(), '^  source not found') < index(s:shown(), 'Notes (no errors)')
      \ && index(s:shown(), 'Notes (no errors)') < match(s:shown(), '^  option for the tools only'), 'faults and notes apart')
CvProject - syn
call s:has('filelist: sim.f -> syn.f', 'comparison: filelist')
call s:has('Macros: 3 added, 1 removed', 'comparison: macros')
call s:has('  + rtl/pads.sv', 'comparison: source added')
call s:has('  - tb/tb.sv', 'comparison: source removed')
call TFalse(filereadable(s:sel), 'nothing selected by comparing')
CvProject - unit
call s:has('top: chip -> leaf_tb', 'comparison: top is a module, not a path')
CvProject
call s:has('  -f ip/ip.f: its paths are read from where it is; if VCS does not find these files, write -F for -f in sim.f', '-f in another directory')
call s:has('Notes (no errors)', 'which is no fault')
call TTrue(index(s:shown(), 'Notes (no errors)') < match(s:shown(), '^  -f ip/ip.f: '), 'and is listed as a note')

" ---- :CvProfile switches everything --------------------------------------------------
CvProfile syn
call TEqual(readfile(s:sel), ['syn'], 'selection written')
call TEqual(readfile(s:toml), s:toml_before, 'lazyverilog.toml untouched')
call s:has('filelist: sim.f -> syn.f', 'switch shows the difference')
call s:has('  source not found: rtl/lost.sv   <- syn.f', 'and what is missing')
call TEqual(s:ports(['i_data:16', 'i_scan:1', 'o_data:16']), ['i_data:16', 'i_scan:1', 'o_data:16'],
      \ 'editor: 16 bits and the scan port of synthesis')
let s:p = cavim#eda#project()
call TEqual([s:p.filelist, s:p.defines, s:p.top, s:p.profile],
      \ [s:dir . '/syn.f', ['SYNTHESIS', 'WIDTH=16'], 'chip', 'syn'], 'tools: the profile')
call TEqual(s:p.workdir, s:dir . '/.cache/lazyverilog/eda/profile-syn', 'tools: their output kept apart')
let s:cmd = join(cavim#eda#vcs_command(s:p, []))
call TMatch(s:cmd, '-F ' . s:dir . '/syn.f +define+SYNTHESIS +define+WIDTH=16 -top chip ', 'VCS command')
call TFalse(s:cmd =~# 'SIM', 'VCS command: no macro of [design]')
call TMatch(join(readfile(cavim#eda#spyglass_project(s:p, 'lint/lint_rtl')), "\n"),
      \ 'sourcelist ' . s:dir . '/syn.f\_.*set_option top chip\_.*define {SYNTHESIS}', 'SpyGlass project')
call TMatch(join(cavim#verdi#command(s:p, [], '', 'x.tcl')), 'syn.f +define+SYNTHESIS +define+WIDTH=16 -top chip', 'Verdi command')

" ---- vcode lines in the toml, from the menu --------------------------------------------
let g:cavim.test_selects = ['unit']
CvProfile
call TEqual(g:cavim_last_select, ['[design]', 'broken', 'syn  (selected)', 'unit'], 'menu')
call TEqual(g:cavim_last_select_cursor, 2, 'menu starts on the selected one')
let s:p = cavim#eda#project()
call TEqual([readfile(s:p.filelist), s:p.defines, s:p.top],
      \ [[s:dir . '/rtl/leaf.sv', s:dir . '/tb/leaf_tb.sv'], ['SIM'], 'leaf_tb'], 'inline lines; define stays that of [design]')

call TMatch(cavim#ui#status_diag(), '^ \[unit\]', 'status line: the profile')
" The module being edited is not below the top of the profile: says so, and not
" "set top in [design]", which the profile overrides.
messages clear
CvConnectExport u_leaf.o_data o_more
let s:said = execute('messages')
call TMatch(s:said, 'chip is not instantiated under the top', 'export: refused')
call TMatch(s:said, 'profile unit is selected, .* uses chip: :cvprojectswitch', 'export: the profile is why')
call TFalse(s:said =~# 'set top', 'export: no useless advice: ' . s:said)

" A module nothing instantiates: with which profile, and which others there are.
execute 'edit' s:dir . '/tb/leaf_tb.sv'
messages clear
CvImpact
call TMatch(execute('messages'), 'CvImpact leaf_tb: nothing instantiates it with unit (:cvprojectswitch: -, broken, syn)', 'impact of the top')
execute 'edit' s:dir . '/rtl/chip.sv'

" ---- a profile without sources, unknown names, cancel -------------------------------------
let g:cavim.test_confirms = [2]
CvProfile broken
call TEqual(cavim#profile#selected(s:dir), 'unit', 'a profile without files needs a yes')
CvProfile nosuch
call TEqual(cavim#profile#selected(s:dir), 'unit', 'unknown name: unchanged')
call TMatch(execute('messages'), 'no \[profile.nosuch\] in lazyverilog.toml (there are: broken, syn, unit; - for \[design\] alone)', 'unknown name: said so')
let g:cavim.test_selects = [-1]
CvProfile
call TEqual(cavim#profile#selected(s:dir), 'unit', 'cancelled menu: unchanged')

" ---- a running Verdi of another profile (a stand-in that just runs) ---------------------------
call writefile(['#!/bin/sh', 'echo "$*" >> ' . shellescape(s:dir . '/verdi.calls'), 'exec sleep 60'], s:dir . '/verdi')
call setfperm(s:dir . '/verdi', 'rwxr-xr-x')
let s:eda = get(g:cavim, 'eda', {})
let g:cavim.eda = extend(copy(s:eda), {'verdi': s:dir . '/verdi', 'save_before_run': 'disk'})
function! s:calls(n) abort
  for l:i in range(50)
    let l:c = filereadable(s:dir . '/verdi.calls') ? readfile(s:dir . '/verdi.calls') : []
    if len(l:c) >= a:n
      break
    endif
    sleep 100m
  endfor
  return l:c
endfunction
Verdi
call TMatch(get(s:calls(1), 0, ''), '/vcode.f .*-top leaf_tb', 'Verdi started on the selected profile')
call TEqual(cavim#verdi#other_profile(cavim#eda#project()), 0, 'same profile: nothing to ask')
CvProfile syn
call s:has('  ! the running Verdi still shows profile unit; the next :verdi asks', 'switch mentions the running Verdi')
let g:cavim.test_confirms = [3]
Verdi
call TEqual(len(s:calls(1)), 1, 'cancel: Verdi left alone')
let g:cavim.test_confirms = [1]
Verdi
call TMatch(get(s:calls(2), 1, ''), '/syn.f .*-top chip', 'restart: Verdi on the new profile')
call cavim#verdi#close()
let g:cavim.eda = s:eda

" ---- the real tool, where there is one ---------------------------------------------------------
if executable('vcs')
  CvProfile unit
  Vcs
  call TEqual(cavim#eda#wait('VCS', 90000), 0, 'VCS finished without errors')
  call TTrue(executable(s:dir . '/.cache/lazyverilog/eda/profile-unit/vcs/simv'), 'VCS built the unit profile in its own directory')
else
  call TNote('real VCS SKIPPED (no vcs)')
endif

" ---- back, and a selection that is gone from the toml --------------------------------------
CvProfile -
call TEqual(cavim#profile#selected(s:dir), '', 'back to [design]')
call TEqual(s:ports(['i_data:8', 'o_data:8']), ['i_data:8', 'o_data:8'], 'editor: as before')
call writefile(['renamed'], s:sel)
call TEqual(cavim#eda#project().filelist, s:dir . '/sim.f', 'selected profile gone: [design]')
CvProject
call TMatch(join(s:shown(), "\n"), 'no \[profile.renamed\]; \[design\] is used', 'selected profile gone: said so')
call TEqual(cavim#profile#complete('', '', 0), ['-', 'broken', 'syn', 'unit'], 'completion')

" ---- a tree on the screen shows the new profile ---------------------------------------------
CvProfile -
execute 'edit' s:dir . '/rtl/chip.sv'
RtlTree
let s:tree = cavim#ui#find_buffer('CavimRtlTree')
function! s:rows() abort
  return map(getbufline(s:tree, 4, '$'), 'matchstr(v:val, "\\a\\w* *(\\w\\+)\\|\\a\\w*")')
endfunction
call TEqual(s:rows(), ['chip', 'leaf (u_leaf)'], 'tree of [design]')
" The server reads the new profile meanwhile; the tree says it is old till then.
function! s:tree_after(profile) abort
  execute 'CvProfile' a:profile
  let l:marked = getbufline(s:tree, 1)[0] =~# '^RtlTree .*) \[old profile, r: refresh\]$'
  for l:i in range(100)
    if getbufline(s:tree, 1)[0] !~# 'old profile'
      break
    endif
    sleep 100m
  endfor
  return [l:marked] + s:rows()
endfunction
call TEqual(s:tree_after('syn'), [1, 'chip', 'leaf (u_leaf)', 'pads (u_pads)'], 'tree of the new profile, without a command')
call TEqual(expand('%:t'), 'chip.sv', 'the cursor stays in the source')
call TEqual(s:tree_after('-'), [1, 'chip', 'leaf (u_leaf)'], 'and back')
CvProfile syn
call TEqual(s:tree_after('-'), [1, 'chip', 'leaf (u_leaf)'], 'two switches at once: the tree of the last one')

RtlTreeElab
call TMatch(getbufline(s:tree, 1)[0], '^RtlTreeElab .*)$', 'elaborated tree')
CvProfile syn
call TMatch(getbufline(s:tree, 1)[0], '^RtlTreeElab .*) \[old profile, r: refresh\]$', 'elaborated tree: marked as old')
call win_execute(cavim#ui#window_for_buffer(s:tree), 'normal r')
call TEqual(s:rows(), ['chip', 'leaf (u_leaf)', 'pads (u_pads)'], 'elaborated tree: r shows the new profile')
call TFalse(getbufline(s:tree, 1)[0] =~# 'old profile', 'and the mark is gone')
call TDone('test_profile')

" The options of VCS, SpyGlass and Verdi that belong to a project come from [eda]
" of its lazyverilog.toml: nothing of it has to be in the vimrc.
execute 'source' fnameescape(expand('<sfile>:p:h') . '/lib.vim')
set nomore hidden columns=200
let $CV_EDA_VIP = '/cad/vip'
let s:dir = resolve(TCopyFixture('eda_toml'))
let s:toml = s:dir . '/lazyverilog.toml'
execute 'edit' s:dir . '/rtl/chip.sv'
call TTrue(TWaitForServer(), 'ready')

sleep 500m
call TFalse(execute('messages') =~# '\[eda', 'the server knows the section: ' . execute('messages'))

" ---- all of it from the toml ------------------------------------------------
let s:p = cavim#eda#project()
call TEqual([s:p.top, s:p.workdir], ['tb_top', s:dir . '/sim/out'], 'top; workdir below the toml')
let s:cmd = join(cavim#eda#vcs_command(s:p, []))
call TMatch(s:cmd, '^vcs -full64 -sverilog +incdir+/cad/vip/inc -F ', 'vcs_args replace the defaults, variables replaced')
call TMatch(s:cmd, ' -top tb_top ', 'VCS: top')
let s:cmd = join(cavim#verdi#command(s:p, [], '', 'x.tcl'))
call TMatch(s:cmd, '^verdi -sv -F .* -top tb_top ', 'Verdi: arguments and top')
let s:cmd = join(cavim#verdi#command(s:p, ['-ssf', 'a.fsdb', '-top', 'tb_unit'], '', 'x.tcl'))
call TMatch(s:cmd, ' -top tb_unit$', 'Verdi: -top in the command')
call TFalse(s:cmd =~# 'tb_top', 'and not that of the project as well')
call TEqual(cavim#eda#design_top(s:p), 'CHIP', 'SpyGlass: the design, not the testbench')
let s:prj = readfile(cavim#eda#spyglass_project(s:p, 'lint/lint_rtl'))
call TTrue(index(s:prj, 'waive -rule {W240}') > 0, 'spyglass_prj')
call TEqual(filter(copy(s:prj), 'v:val =~# "mthresh"'), ['set_option mthresh 9_999'], 'its own mthresh')
call TEqual(cavim#eda#config(s:toml).spyglass_mthresh, 100000, 'a number')
call TEqual(cavim#eda#config(s:toml).wave_scope, {'CHIP': '/tb_top/U_DUT'}, 'wave_scope')

" ---- over the vimrc, which keeps what the toml does not say ----------------------
call cavim#config_set({'eda': {'top': 'other', 'spyglass_goal': 'x/y', 'open_quickfix': 0,
      \ 'wave_scope': {'CHIP': '/old', 'DSP': '/tb_dsp/dut'}}})
call TEqual(cavim#eda#project().top, 'tb_top', 'the project before the vimrc')
let s:c = cavim#eda#config(s:toml)
call TEqual([s:c.spyglass_goal, s:c.open_quickfix], ['lint/lint_rtl_fast', 0], 'goal; own preference kept')
call TEqual(s:c.wave_scope, {'CHIP': '/tb_top/U_DUT', 'DSP': '/tb_dsp/dut'}, 'tops of other projects kept')
call TEqual(cavim#config().eda.top, 'other', 'g:cavim itself is as set')
call TEqual(cavim#eda#config('').top, 'other', 'no toml: the vimrc')

" ---- the real commands: goal, top and output directory ---------------------------------
let s:fake = s:dir . '/fake.sh'
call writefile(['#!/bin/sh', 'echo "$@" > ' . s:dir . '/args'], s:fake)
call setfperm(s:fake, 'rwxr-xr-x')
call cavim#config_set({'eda': {'vcs': s:fake, 'spyglass': s:fake}})
SpyGlass
call cavim#eda#wait('SpyGlass', 20000)
call TMatch(readfile(s:dir . '/args')[0], '-project ' . s:dir . '/sim/out/spyglass/runs/.* -goals lint/lint_rtl_fast$', ':SpyGlass')
let s:prj = readfile(matchstr(readfile(s:dir . '/args')[0], '-project \zs\S\+'))
call TTrue(index(s:prj, 'set_option top CHIP') > 0, ':SpyGlass: top of the design')
Vcs
call cavim#eda#wait('VCS', 20000)
call TMatch(readfile(s:dir . '/args')[0], ' -top tb_top ', ':Vcs')

" ---- :CvProject says which top each tool gets -----------------------------------------------
CvProject
let s:shown = join(getbufline(cavim#ui#find_buffer('CavimPreview'), 1, '$'), "\n")
call TMatch(s:shown, 'top          tb_top; SpyGlass: CHIP', ':CvProject')

" ---- profiles: their own top, else that of [eda] --------------------------------------------
let s:q = cavim#eda#project(expand('%:p'), 'syn')
call TEqual([s:q.top, s:q.workdir], ['CHIP', s:dir . '/sim/out/profile-syn'], 'top of the profile')
call TEqual(cavim#eda#project(expand('%:p'), 'fast').top, 'tb_top', 'a profile without one')

" ---- other ways to write it, and mistakes ------------------------------------------------
let s:head = ['[design]', 'vcode = "flist/sim.f"']
call writefile(s:head + ['[ eda ]', 'wave_scope = { "CHIP" = "/a/b", DSP = ''/c'' }', 'top = 3', 'vcs_args = "-full64"',
      \ 'spyglass_mthresh = "1"', 'open_quickfix = 1', '# top = "no"'], s:toml)
call TEqual(cavim#eda#read_eda(s:toml), {'wave_scope': {'CHIP': '/a/b', 'DSP': '/c'}}, 'inline table; wrong types left out')
call writefile(s:head + ['[eda]', 'wave_scope.CHIP = "/a/b"', '[lint]', 'top = "x"'], s:toml)
call TEqual(cavim#eda#read_eda(s:toml), {'wave_scope': {'CHIP': '/a/b'}}, 'dotted key; other sections are not [eda]')
call writefile(s:head + ['top = "CHIP"'], s:toml)
call TEqual(cavim#eda#project().top, 'other', 'no [eda]: the vimrc as before')
call TEqual(cavim#eda#design_top(cavim#eda#project()), 'other', 'and for SpyGlass')
call cavim#config_set({'eda': {'top': ''}})
CvProject
let s:shown = join(getbufline(cavim#ui#find_buffer('CavimPreview'), 1, '$'), "\n")
call TMatch(s:shown, 'top          (the tool finds it; top = "..." in \[eda\] of lazyverilog.toml names it); SpyGlass: CHIP', 'where to name it')

" ---- :CvWave and the instances it offers --------------------------------------------------
execute 'edit' s:dir . '/dsp/dsp.sv'
call TTrue(TWaitForServer(), 'second project')
let s:scope = ''
for s:i in range(100)
  try
    let s:scope = cavim#wave#target('DSP.i_clk').scope
    break
  catch /^Wave:/
    sleep 100m
  endtry
endfor
call TEqual(s:scope, '/tb_dsp/U_DUT', ':CvWave: the scope of the project')
unlet $CV_EDA_VIP
call TDone('test_eda_toml')

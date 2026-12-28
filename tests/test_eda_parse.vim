" EDA integration, tool-independent parts: lazyverilog.toml reading, command
" construction, and the VCS-log / SpyGlass-report parsers on output in
" the form of VCS T-2022.06 and SpyGlass T-2022.06-1 (testdata/eda_logs).
execute 'source' fnameescape(expand('<sfile>:p:h') . '/lib.vim')

" --- lazyverilog.toml -------------------------------------------------------
let s:dir = TCopyFixture('eda_proj')
let s:d = cavim#eda#read_design(s:dir . '/lazyverilog.toml')
call TEqual(s:d.vcode, 'rtl/design.f', 'vcode string (trailing comment ignored)')
call TEqual(s:d.define, ['SYNTHESIS', 'WIDTH=8'], 'multi-line define array')
let s:i = cavim#eda#read_design(s:dir . '/inline/lazyverilog.toml')
call TEqual(s:i.vcode, ['+incdir+inc', '../rtl/m_leaf.sv', '../rtl/m_top.sv'], 'inline vcode array, both quote styles')

let s:p = cavim#eda#project(s:dir . '/rtl/m_top.sv')
call TEqual(get(s:p, 'error', ''), '', 'project resolves')
call TEqual(s:p.root, s:dir, 'root = toml dir')
call TEqual(s:p.filelist, s:dir . '/rtl/design.f', 'filelist absolute')
call TEqual(s:p.workdir, s:dir . '/.cache/lazyverilog/eda', 'default workdir under .cache')
call TTrue(isdirectory(s:p.workdir), 'workdir created')

let s:pi = cavim#eda#project(s:dir . '/inline/x.sv')
call TEqual(s:pi.filelist, s:dir . '/inline/.cache/lazyverilog/eda/vcode.f', 'inline vcode written to workdir')
call TEqual(readfile(s:pi.filelist), ['+incdir+' . s:dir . '/inline/inc', s:dir . '/inline/../rtl/m_leaf.sv', s:dir . '/inline/../rtl/m_top.sv'],
      \ 'inline entries made absolute, those in options too')

" Paths inside options, and comments with quotes and brackets.
let s:l = TCopyFixture('lint_project') . '/inline'
let s:pi = cavim#eda#project(s:l . '/x.sv')
call TEqual(readfile(s:pi.filelist), ['+define+A=1', '+incdir+' . s:l . '/inc+/abs/inc', '-v ' . s:l . '/lib/cell.v',
      \ '-y ' . s:l . '/lib', '-sverilog ' . s:l . '/rtl/m1.sv -timescale 1ns/1ps', '$RTL/m2.sv', '/abs/m3.sv',
      \ '-f ' . s:l . '/sub.f'], 'every path below the toml, nothing out of a comment')
call TEqual(cavim#eda#read_design(s:l . '/lazyverilog.toml').top, 'm1', 'the lines after the array are read')
call writefile(['[design]', 'vcode = ["a.sv # old/b.sv", "# c.sv", "d.sv // old/e.sv"]'], s:l . '/lazyverilog.toml.new')
call rename(s:l . '/lazyverilog.toml.new', s:l . '/lazyverilog.toml')
call TEqual(filter(readfile(cavim#eda#project(s:l . '/x.sv').filelist), '!empty(v:val)'),
      \ [s:l . '/a.sv', s:l . '/d.sv // old/e.sv'], 'a comment in an entry')

call TMatch(get(cavim#eda#project('/'), 'error', ''), 'no lazyverilog.toml', 'no toml: clear error')

let s:cmd = cavim#eda#vcs_command(s:p, ['+vcs+lic+wait'])
call TEqual(s:cmd[0 : 4], ['vcs', '-full64', '-sverilog', '+lint=all,noNS', '-timescale=1ns/1ps'], 'vcs default args (rule 4: #DLY = 100 ps in RTL without `timescale)')
call TTrue(index(s:cmd, '-F') >= 0 && s:cmd[index(s:cmd, '-F') + 1] ==# s:p.filelist, 'filelist via -F')
call TTrue(index(s:cmd, '+define+WIDTH=8') >= 0, 'defines passed')
call TTrue(index(s:cmd, '-l') >= 0 && s:cmd[index(s:cmd, '-l') + 1] =~# '/eda/vcs/vcs.log$', 'log in workdir')
call TEqual(s:cmd[-1], '+vcs+lic+wait', 'extra args last')

let s:prj = readfile(cavim#eda#spyglass_project(s:p, 'lint/lint_rtl'))
call TEqual(s:prj[0], 'read_file -type sourcelist ' . s:p.filelist, 'prj reads the filelist')
call TTrue(index(s:prj, 'set_option define {WIDTH=8}') >= 0, 'prj define')
call TEqual(s:prj[-1], 'current_goal lint/lint_rtl', 'prj goal')
call TTrue(index(s:prj, 'set_option mthresh 65536') >= 0, 'a FIFO of wide words is no black box')
for [s:set, s:want] in [[{'spyglass_mthresh': 0}, []], [{'spyglass_mthresh': 100}, ['set_option mthresh 100']],
      \ [{'spyglass_mthresh': 65536, 'spyglass_prj': ['set_option mthresh 9999']}, ['set_option mthresh 9999']]]
  call cavim#config_set({'eda': s:set})
  call TEqual(filter(readfile(cavim#eda#spyglass_project(s:p, 'lint/lint_rtl')), 'v:val =~# "mthresh"'), s:want, 'mthresh: ' . string(s:set))
endfor
call cavim#config_set({'eda': {'spyglass_prj': [], 'spyglass_mthresh': 65536}})

" Rule 4 waiver: the bundled awl goes in through eda.spyglass_prj,
" before current_goal (checked with SpyGlass T-2022.06: 1 message waived).
let s:awl = g:cv_root . '/templates/eda/dly.awl'
call TEqual(globpath(&rtp, 'templates/eda/dly.awl', 0, 1)[0], s:awl, 'the README expression finds dly.awl on runtimepath')
call TTrue(index(readfile(s:awl), 'waive -rule {CheckDelayTimescale-ML} -comment {DLY: time unit from vcs -timescale}') >= 0, 'dly.awl waives CheckDelayTimescale-ML')
call cavim#config_set({'eda': {'spyglass_prj': ['read_file -type awl ' . s:awl]}})
let s:prj = readfile(cavim#eda#spyglass_project(s:p, 'lint/lint_rtl'))
call TEqual(s:prj[-2 :], ['read_file -type awl ' . s:awl, 'current_goal lint/lint_rtl'], 'awl line before the goal')
call cavim#config_set({'eda': {'spyglass_prj': []}})

" --- VCS logs ---------------------------------------------------------------
let s:logs = g:cv_root . '/testdata/eda_logs'
let s:it = cavim#eda#parse_vcs_log(readfile(s:logs . '/vcs_lint.log'), '/w')
call TEqual(len(s:it), 3, 'lint log: 3 messages')
call TEqual([s:it[0].type, s:it[0].filename, s:it[0].lnum], ['W', '/w/m_top.sv', 5], 'Lint-[UI] location')
call TEqual(s:it[0].text, '[UI] Unused input: i_unused', 'Lint-[UI] text (short)')
call TEqual(s:it[1].text, "[ONGS] Output never gets set: Output port 'o_flag' has never been assigned to any value.", 'Lint-[ONGS] text')
call TEqual([s:it[2].lnum, s:it[2].text[: 6]], [12, '[WMIA-L'], 'width mismatch')

let s:it = cavim#eda#parse_vcs_log(readfile(s:logs . '/vcs_error.log'), '/w')
call TEqual(map(copy(s:it), '[v:val.type, get(v:val, "filename", ""), v:val.lnum]'),
      \ [['E', '/w/m_leaf.sv', 5]], 'error log: IND error with location')
" A message without a location (as VCS T-2022.06 writes it).
let s:it = cavim#eda#parse_vcs_log([
      \ "Warning-[PMFO] Potential misusage of '-f/-F' option",
      \ "  Potential misusage of '-f/-F' option, which can only be used in non-UUM ",
      \ '  flow.',
      \ '',
      \ 'Error-[SFCOR] Source file cannot be opened',
      \ '  Source file "m_top.sv" cannot be opened for reading due to ''No such file or ',
      \ "  directory'.",
      \ ], '/w')
call TEqual(map(copy(s:it), '[v:val.type, has_key(v:val, "filename"), v:val.lnum]'),
      \ [['W', 0, 0], ['E', 0, 0]], 'messages without "file", line stay unlocated')

let s:it = cavim#eda#parse_vcs_log(readfile(s:logs . '/vcs_syntax.log'), '/w')
call TEqual(len(s:it), 1, 'syntax log: one message')
call TEqual([s:it[0].type, s:it[0].filename, s:it[0].lnum], ['E', '/w/m_syn.sv', 6], 'location from "file", line: text')

" --- SpyGlass moresimple.rpt -------------------------------------------------
let s:it = cavim#eda#parse_moresimple(readfile(s:logs . '/moresimple.rpt'), '/ignored')
call TEqual(len(s:it), 4, 'report: 4 messages')
let s:w = filter(copy(s:it), 'v:val.type ==# "W"')
call TEqual(map(copy(s:w), '[fnamemodify(v:val.filename, ":t"), v:val.lnum, v:val.text]'),
      \ [['m_top.sv', 5, "[W240] Input 'i_unused' declared but not read.[Hierarchy: ':m_top']"],
      \  ['m_top.sv', 15, "[W287b] Instance output port 'o_b' is not connected"]], 'warnings: file/line/rule/message')
call TEqual(fnamemodify(s:w[0].filename, ':h'), '/work/proj/p2', 'paths relative to report Working Directory')
call TEqual(s:it[0].type, 'I', 'Info severity')

" --- quickfix population via :VcsLog ------------------------------------------
call cavim#config_set({'eda': {'open_quickfix': 0, 'log_base': '/w'}})
execute 'VcsLog' fnameescape(s:logs . '/vcs_lint.log')
let s:qf = getqflist({'title': 1, 'items': 1})
call TEqual(s:qf.title, 'VCS', 'quickfix title')
call TEqual(len(s:qf.items), 3, 'quickfix items')
call TEqual(s:qf.items[0].lnum, 5, 'quickfix lnum')
execute 'SpyGlassReport' fnameescape(s:logs . '/moresimple.rpt')
call TEqual(getqflist({'title': 1}).title, 'SpyGlass', 'SpyGlassReport fills quickfix')

" --- Verdi: generated rc, init Tcl, command line --------------------------------
let s:base = ['[Editor]', 'editorName = TurboEditor', '[Emacs]', 'EmacsFont = "Clean 14"',
      \ '[OtherEditor]', 'cmd1 = "xterm -e"', 'name = "vi"', 'options = "+${CurLine} ${CurFullFileName}"',
      \ '[Print]', 'PrinterName = lp']
let s:rc = cavim#verdi#make_rc(s:base, '/b/vim', 'GVIM1')
call TTrue(index(s:rc, 'editorName = OtherEditor') == index(s:rc, '[Editor]') + 1, 'editorName replaced in place')
call TTrue(index(s:rc, 'name = "/b/vim"') > index(s:rc, '[OtherEditor]'), 'editor name set')
call TTrue(index(s:rc, 'options = "--servername GVIM1 --remote-silent +${CurLine} ${CurFullFileName}"') > 0, 'remote options set')
call TTrue(index(s:rc, 'cmd1 = ""') > 0, 'no terminal prefix')
call TTrue(index(s:rc, 'EmacsFont = "Clean 14"') > 0 && index(s:rc, 'PrinterName = lp') > 0, 'other settings kept')
call TEqual(len(s:rc), len(s:base), 'no duplicated keys')
let s:rc2 = cavim#verdi#make_rc(['[Print]', 'PrinterName = lp'], '/b/vim', 'S')
call TTrue(index(s:rc2, '[OtherEditor]') > 0 && index(s:rc2, 'editorName = OtherEditor') > 0, 'missing sections added')
call TMatch(join(cavim#verdi#init_tcl('/w/p'), "\n"), 'socket -server cv_accept -myaddr 127.0.0.1 0', 'init Tcl opens localhost server')
let s:vc = cavim#verdi#command(s:p, ['-ssf', 'a.fsdb'], '/w/rc', '/w/i.tcl')
call TEqual(s:vc[0 : 2], ['verdi', '-sv', '-nologo'], 'verdi default args')
call TTrue(index(s:vc, '-rcFile') >= 0 && index(s:vc, '-play') >= 0, 'rc and init passed')
call TEqual(s:vc[-2 :], ['-ssf', 'a.fsdb'], 'extra verdi args last')

" Nested config merges over defaults.
call cavim#config_set({'eda': {'top': 'm_top'}})
call TEqual(cavim#config().eda.top, 'm_top', 'eda.top set')
call TEqual(cavim#config().eda.spyglass_goal, 'lint/lint_rtl', 'other eda defaults kept')

call TDone('test_eda_parse')

" The commands are typed and completed in lowercase.
execute 'source' fnameescape(expand('<sfile>:p:h') . '/lib.vim')

let s:dir = TCopyFixture('lint')
execute 'cd' fnameescape(s:dir)
call writefile(['x'], s:dir . '/run.log')
execute 'edit' s:dir . '/m_top.sv'
call TTrue(TWaitForServer(), 'server ready (for :cvinfo with the server attached)')

" <F12> on the command line records it (and the popup) without changing it.
let g:seen = []
function! Grab() abort
  call add(g:seen, {'line': getcmdline(), 'pop': cavim#cmdline#popup_lines(),
        \ 'popwin': cavim#cmdline#popup()})
  return ''
endfunction
cnoremap <expr> <F12> Grab()
" Type keys on the ':' line, record, then abandon the line.
function! s:on_cmdline(keys) abort
  let g:seen = []
  call feedkeys(':' . a:keys . "\<F12>\<C-U>\<C-C>", 'xt')
  return g:seen[-1]
endfunction

call TEqual(maparg('<CR>', 'c'), 'cavim#cmdline#enter()', '<CR> taken on the command line')
call TMatch(cavim#cmdline#status(), '^on (<Tab> <S-Tab> <CR>)$', ':CvInfo status: on')

" --- command names ----------------------------------------------------------------
call TEqual(s:on_cmdline("cvinf\<Tab>").line, 'cvinfo', ':cvinf<Tab> -> cvinfo')
call TEqual(s:on_cmdline("cvinf\<Tab>").pop, [], 'one candidate: no popup')
let s:g = s:on_cmdline("cva\<Tab>")
call TEqual(s:g.line, 'cvaction', ':cva<Tab> -> cvaction')
call TEqual(s:g.pop, ['> cvaction', '  cvautowire'], 'popup lists both, > marks the current')
call TEqual(s:on_cmdline("cva\<Tab>\<Tab>").line, 'cvautowire', '<Tab> again cycles')
call TEqual(s:on_cmdline("cva\<Tab>\<Tab>\<Tab>").line, 'cvaction', 'and wraps around')
call TEqual(s:on_cmdline("cva\<Tab>\<S-Tab>").line, 'cvautowire', '<S-Tab> goes back (wrapping)')
call TEqual(s:on_cmdline("cva\<S-Tab>").line, 'cvautowire', '<S-Tab> first: the last candidate')
let s:g = s:on_cmdline("cva\<Tab>\<Cmd>sleep 50m\<CR>")
call TTrue(s:g.popwin > 0, 'the popup is shown on screen')
let s:pop = map(s:on_cmdline("ver\<Tab>").pop, 'v:val[2:]')
call TTrue(len(filter(['verbose', 'verdi', 'verdiclose', 'verditcl', 'version', 'vertical'],
      \ 'index(s:pop, v:val) < 0')) == 0, ':ver<Tab>: our commands and Vim''s own: ' . string(s:pop))
call TEqual(s:on_cmdline("cvlintal\<Tab>").line, 'cvlintall', ':cvlintal<Tab> -> cvlintall')
call TEqual(map(s:on_cmdline("cvconnect\<Tab>").pop, 'v:val[2:]'),
      \ ['cvconnect', 'cvconnectcheck', 'cvconnectexport', 'cvconnectgroup'], 'the variants of an object are together')

" the old names complete to the new ones and are not listed
call TEqual(s:on_cmdline("lintal\<Tab>").line, 'cvlintall', ':lintal<Tab> -> cvlintall')
call TEqual(s:on_cmdline("rtltreee\<Tab>").line, 'cvtreeelab', ':rtltreee<Tab> -> cvtreeelab')
call TEqual(s:on_cmdline("cvtom\<Tab>").line, 'cvprojectnew', ':cvtom<Tab> -> cvprojectnew')
call TEqual(filter(map(s:on_cmdline("cv\<Tab>").pop, 'v:val[2:]'),
      \ 'index(["cv", "cvtoml", "cvprofile", "cvrescan", "cvreg", "cvfavs", "cvcheckgroup"], v:val) >= 0'), [],
      \ ':cv<Tab> lists neither old names nor :cv itself')

" --- arguments ----------------------------------------------------------------------
let s:g = s:on_cmdline("cvtree \<Tab>")
call TEqual(s:g.line, 'cvtree align', 'customlist argument: :cvtree <Tab> -> align')
call TEqual(s:g.pop, ['> align', '  noalign'], 'argument candidates in the popup')
call TEqual(s:on_cmdline("rtltree \<Tab>\<Tab>").line, 'rtltree noalign', 'argument cycling, under an old name too')
call TEqual(s:on_cmdline("vcslog run\<Tab>").line, 'vcslog run.log', 'file argument: :vcslog run<Tab>')
call TEqual(s:on_cmdline("cvstop \<Tab>").line, 'cvstop VCS', ':cvstop <Tab> -> VCS')

" --- ranges -------------------------------------------------------------------------
call TEqual(s:on_cmdline("'<,'>cvform\<Tab>").line, "'<,'>cvformat", 'with a range')
call TEqual(s:on_cmdline("1,3cvform\<Tab>").line, '1,3cvformat', 'with a number range')
let g:seen = []
call feedkeys("ggVj:cvform\<Tab>\<F12>\<C-U>\<C-C>\<Esc>", 'xt')
call TEqual(g:seen[-1].line, "'<,'>cvformat", 'visual mode: the range Vim inserts is kept')

" --- not ours: Vim's own completion -------------------------------------------------
set noignorecase
call TEqual(s:on_cmdline("colo\<Tab>").line, 'colorscheme', ':colo<Tab> -> colorscheme (Vim)')
set ignorecase
call TEqual(s:on_cmdline("e run.l\<Tab>").line, 'e run.log', ':e run.l<Tab> -> file (Vim)')
call TEqual(s:on_cmdline("set nonu\<Tab>").line, 'set nonumber', ':set nonu<Tab> (Vim)')
let s:vim_own = s:on_cmdline("lint\<Left>" . nr2char(&wildcharm)).line
call TEqual(s:on_cmdline("lint\<Left>\<Tab>").line, s:vim_own,
      \ 'cursor not at the end: <Tab> does what Vim''s own completion does')

" Where Vim completes nothing it inserts the tab, as without our mapping.
call TEqual(s:on_cmdline("normal ix\<Tab>").line, "normal ix\<Tab>", ':normal: a literal tab')
call TEqual(s:on_cmdline("Connect x\<Tab>").line, "Connect x\<Tab>", 'a command without completion: the same')
call TEqual(s:on_cmdline("cvinterface x\<Tab>").line, 'cvinterface x', 'its lowercase name: nothing is inserted')

" --- arguments: blanks, variables, directories ----------------------------------------
for s:d in ['work/rtl', 'work/tb', 'only dir/sub', 'a$b/in']
  call mkdir(s:dir . '/' . s:d, 'p')
endfor
let $CV_LONG_NAME = s:dir . '/work'
call TEqual(s:on_cmdline("cvprojectnew on\<Tab>").line, 'cvprojectnew only\ dir/', 'a name with a blank is escaped')
call TEqual(s:on_cmdline("cvprojectnew only\\ dir/\<Tab>").line, 'cvprojectnew only\ dir/sub/', 'and completed after the blank')
call TEqual(s:on_cmdline("cvprojectnew on\<Tab>\<Tab>").line, 'cvprojectnew only\ dir/sub/', 'one candidate: the next <Tab> goes into the directory')
call TEqual(s:on_cmdline("cvprojectnew a$\<BS>\<Tab>\<Tab>").line, 'cvprojectnew a\$b/in/', 'a $ in a name')
call TEqual(s:on_cmdline("cvprojectnew $CV_LONG\<Tab>").line, 'cvprojectnew $CV_LONG_NAME', 'a variable keeps its $')
call TEqual(s:on_cmdline("cvprojectnew $CV_LONG_NAME/r\<Tab>").line, 'cvprojectnew ' . s:dir . '/work/rtl/', 'a path below a variable')
call TEqual(s:on_cmdline("cvprojectnew wo\<Tab>\<Tab>\<Tab>").line, 'cvprojectnew work/tb/', 'then its entries cycle')
call TEqual(s:on_cmdline("verdi -ssf on\<Tab>").line, 'verdi -ssf only\ dir/', 'a later argument')
call TEqual(s:on_cmdline("cvnew rtl on\<Tab>\<Tab>").line, 'cvnew rtl only\ dir/sub/', ':cvnew')
call TEqual(s:on_cmdline("cvnew rtl $CV_LONG\<Tab>").line, 'cvnew rtl $CV_LONG_NAME', ':cvnew with a variable')

" --- a list longer than the screen --------------------------------------------------------
let s:lines = &lines
set lines=12
let g:pos = {}
function! Pos() abort
  let g:pos = popup_getpos(cavim#cmdline#popup())
  return ''
endfunction
for [s:keys, s:last] in [["cv\<Tab>", 0], ["cv\<S-Tab>", 1]]
  call feedkeys(':' . s:keys . "\<Cmd>sleep 50m | call Pos()\<CR>\<F12>\<C-U>\<C-C>", 'xt')
  let s:n = len(g:seen[-1].pop)
  let s:cur = match(g:seen[-1].pop, '^>') + 1
  call TTrue(s:n > 12, 'more candidates than lines')
  call TEqual(s:cur, s:last ? s:n : 1, 'current entry')
  call TEqual(g:pos.line + g:pos.height - 1, &lines - &cmdheight, 'the list ends above the command line')
  call TTrue(g:pos.line >= 1 && s:cur >= g:pos.firstline && s:cur <= g:pos.lastline,
        \ 'the current entry is on the screen: ' . string(g:pos))
endfor
let &lines = s:lines

" --- translation --------------------------------------------------------------------
for [s:in, s:out] in [['1,3cvformat', '1,3CvFormat'], ['cvtree! align', 'CvTree! align'], ['cv', 'Cv'],
      \ ['1,3format', '1,3Format'], ["'<,'>format", "'<,'>Format"],
      \ ['rtltree!', 'RtlTree!'], ['rtltree! align', 'RtlTree! align'], ['cvinfo lint', 'CvInfo lint'],
      \ ['cvstop VCS', 'CvStop VCS'], ['echo ''lint''', 'echo ''lint'''], ['set lint', 'set lint'],
      \ ['cvnew tb', 'CvNew tb'], ['cvnope tb', 'cvnope tb'], ['Format', 'Format'], ['%format', '%Format']]
  call TEqual(cavim#cmdline#translate(s:in), s:out, 'translate ' . s:in)
endfor
" A name of ours that is none names the ones it may have been.
for [s:in, s:pat] in [['cvautoff', 'no command :cvautoff; did you mean :cvaction?'], ['cvconectgroup', 'did you mean :cvconnectgroup'],
      \ ['cvimpct', 'did you mean :cvimpact?'], ['cvlintt x', 'did you mean .*:cvlint?'], ['cvzzz', 'no command :cvzzz  (:cv lists']]
  messages clear
  execute cavim#cmdline#line(s:in)
  call TMatch(execute('messages'), s:pat, 'unknown: ' . s:in)
endfor
call TEqual(cavim#cmdline#line('cvsroot'), 'call cavim#cmdline#unknown(''cvsroot'')', 'unknown: not run')

" --- <CR> runs the real command; the history keeps the lowercase ---------------------
let g:calls = []
function! cavim#cmd_format(range, line1, line2) abort
  call add(g:calls, ['Format', a:range, a:line1, a:line2])
endfunction
function! cavim#tree#command(rev, args) abort
  call add(g:calls, ['RtlTree', a:rev, a:args])
endfunction
call feedkeys(":2,4cvformat\<CR>", 'xt')
call feedkeys(":cvtree! align\<CR>", 'xt')
call feedkeys("ggVj:format\<CR>", 'xt')
call TEqual(g:calls, [['Format', 2, 2, 4], ['RtlTree', 0, 'align'], ['Format', 2, 1, 2]],
      \ '<CR> ran Format with its range, RtlTree with bang and argument, the visual range')
doautocmd SafeState
call TEqual(histget(':', -1), "'<,'>format", 'history keeps the lowercase line')
call TEqual(histget(':', -2), 'cvtree! align', 'and the one before')
call feedkeys(":cvinfo\<CR>", 'xt')
call TTrue(cavim#ui#find_buffer('CavimPreview') > 0, ':cvinfo<CR> opened the info window')
call TEqual(bufname('%'), 'CavimPreview', 'and goes into it')
silent! messages clear
CvOutline
call TMatch(execute('messages'), 'CvOutline: this window shows no SystemVerilog file', ':cvoutline in it says why nothing opens')
call feedkeys('q', 'xt')
call TEqual([bufwinid('CavimPreview'), reg_recording()], [-1, ''], 'q closes it, as in the other panes')
call TMatch(join(getbufline(cavim#ui#find_buffer('CavimPreview'), 1, '$'), "\n"),
      \ 'lowercase  : on', ':cvinfo shows the lowercase status')
doautocmd SafeState
let g:seen = []
call feedkeys(":cvi\<Up>\<F12>\<C-U>\<C-C>", 'xt')
call TEqual(g:seen[-1].line, 'cvinfo', ':cvi<Up> recalls the lowercase entry')
call feedkeys(":Format\<CR>", 'xt')
call TEqual(g:calls[-1][0], 'Format', 'typing the real name still works')

" the keypad's Enter, Ctrl-J and the command-line window run it too
let g:calls = []
call feedkeys(":2,3format\<kEnter>", 'xt')
call feedkeys(":2,4format\<C-J>", 'xt')
call TEqual(g:calls, [['Format', 2, 2, 3], ['Format', 2, 2, 4]], '<kEnter> and <C-J>')
doautocmd SafeState
let g:calls = []
call feedkeys("q:k\<CR>", 'xt')
call feedkeys("q:Go4,5format\<CR>", 'xt')
call feedkeys("q:Go4,6format\<Esc>\<kEnter>", 'xt')
call TEqual(g:calls, [['Format', 2, 2, 4], ['Format', 2, 4, 5], ['Format', 2, 4, 6]], 'q: runs lowercase commands')
doautocmd SafeState
call TEqual(histget(':', -1), '4,6format', 'and the history keeps them')

" searches and other command lines are left alone
only
execute 'buffer' fnameescape(s:dir . '/m_top.sv')
call cursor(1, 1)
call feedkeys("/logic\<CR>", 'xt')
call TEqual([line('.'), histget('/', -1)], [2, 'logic'], '/ search untouched')

" --- the user's own mapping is kept, option off ------------------------------------
cunmap <Tab>
cunmap <S-Tab>
cunmap <CR>
cnoremap <Tab> <C-L>
call cavim#cmdline#setup()
call TEqual([maparg('<Tab>', 'c'), maparg('<CR>', 'c')], ['<C-L>', 'cavim#cmdline#enter()'],
      \ 'user <Tab> mapping kept, <CR> taken')
call TMatch(cavim#cmdline#status(), 'your own command-line mapping kept for <Tab>$', 'status names the kept key')
cunmap <Tab>
cunmap <S-Tab>
cunmap <CR>
call cavim#config_set({'lowercase_commands': 0})
call cavim#cmdline#setup()
call TEqual([maparg('<Tab>', 'c'), maparg('<S-Tab>', 'c'), maparg('<CR>', 'c')], ['', '', ''],
      \ 'lowercase_commands = 0: no command-line mappings')
call TEqual(cavim#cmdline#status(), 'off (lowercase_commands = 0)', 'status: off')

call TDone('test_cmdline_lower')

" What is shown of VCS, SpyGlass and Verdi (written against the 2022 tools):
"  -  VCS quickfix lines keep the code, title and key sentence; the full
"     message shows in a popup above the quickfix window and with :CvEdaDetail.
"  -  SpyGlass leaves Info out of quickfix by default and still counts it.
"  -  Verdi's editor command raises gvim after opening the file.
execute 'source' fnameescape(expand('<sfile>:p:h') . '/lib.vim')

let s:logs = TTestdata('eda_logs_vcs2022')
function! s:texts(log) abort
  return map(cavim#eda#parse_vcs_log(readfile(s:logs . '/' . a:log), '/w'), 'v:val.text')
endfunction

" --- short text, one per kind of message --------------------------------
call TEqual(s:texts('vcs_lint.log'), [
      \ "[TFIPC-L] Too few instance port connections: input port 'i_hold' is not connected.",
      \ '[UI] Unused input: i_unused',
      \ "[ONGS] Output never gets set: Output port 'o_flag' has never been assigned to any value.",
      \ '[WMIA-L] Width mismatch in assignment: The following 16-bit wide expression is assigned to a 8-bit LHS target',
      \ '[PCWM-L] Port connection width mismatch: The following 16-bit expression is connected to 4-bit port "i_data" of module "leaf", instance "u_leaf".',
      \ '[UI] Unused input: i_hold',
      \ ], 'lint log: code, title, key sentence')
call TEqual(s:texts('vcs_ind.log'), ["[IND] Identifier not declared: Identifier 'undeclared_sig' has not been declared yet."], 'IND')
call TEqual(s:texts('vcs_syn.log'), ["[SE] Syntax error: token is 'endmodule'"], 'SE: location prefix dropped')
call TEqual(s:texts('vcs_urmi.log'), ["[CFCILFBI] Cannot find cell in liblist: Cell 'no_such_mod' cannot be found in liblist for binding instance 'urmi_top.u_x'."], 'unknown module')
call TEqual(s:texts('vcs_drv.log'), ['[ICPSD] Illegal combination of drivers: Variable "o_q" is driven by an invalid combination of structural and procedural drivers.'], 'ICPSD: driver code dropped')
call TEqual(s:texts('vcs_port.log'), ['[UPIMI-E] Undefined port in module instantiation: Port "o_nope" is not defined in module ''leaf'' defined in leaf.sv:1'], 'UPIMI: instance code dropped')
for s:log in glob(s:logs . '/vcs_*.log', 0, 1)
  for s:it in cavim#eda#parse_vcs_log(readfile(s:log), '/w')
    call TFalse(s:it.text =~# '<=\|assign \|Source [Ii]nfo\|Expression:\|u_leaf(', 'no copied source: ' . s:it.text)
  endfor
endfor
let s:it = cavim#eda#parse_vcs_log(readfile(s:logs . '/vcs_lint.log'), '/w')
call TEqual([s:it[0].filename, s:it[0].lnum], ['/w/lint_top.sv', 11], 'location kept')
call TEqual(s:it[0].user_data.cv_detail[0 : 2], ['Lint-[TFIPC-L] Too few instance port connections', 'lint_top.sv, 11',
      \ 'lint_top, "leaf u_leaf( .i_clk (i_clk),  .i_data (i_wide),  .o_data (w_d));"'], 'full message kept')
call TEqual(len(cavim#eda#vcs_key(['  Some long sentence ' . repeat('x', 300)])), 199 + strlen('…'), 'long key clipped')

" --- popup above the quickfix window -------------------------------------
call cavim#config_set({'eda': {'open_quickfix': 1, 'log_base': '/w'}})
execute 'VcsLog' fnameescape(s:logs . '/vcs_lint.log')
copen
call TEqual(&buftype, 'quickfix', 'in the quickfix window')
call cursor(1, 1)
doautocmd CursorMoved
let s:pops = popup_list()
call TEqual(len(s:pops), 1, 'popup with the full message')
call TEqual(getbufline(winbufnr(s:pops[0]), 1, '$'), s:it[0].user_data.cv_detail, 'popup shows the whole VCS message')
call TTrue(popup_getpos(s:pops[0]).line + popup_getpos(s:pops[0]).height <= win_screenpos(0)[0], 'popup above the quickfix window')
call cursor(3, 1)
doautocmd CursorMoved
call TEqual(len(popup_list()), 1, 'one popup at a time')
call TEqual(getbufline(winbufnr(popup_list()[0]), 1), ['Lint-[ONGS] Output never gets set'], 'popup follows the cursor')
wincmd p
call TEqual(popup_list(), [], 'leaving quickfix closes it')
wincmd p
doautocmd CursorMoved
call TEqual(len(popup_list()), 1, 'setup: shown again')
execute 'edit' fnameescape(TTestdata('eda_proj/lazyverilog.toml'))
call TEqual([&buftype, popup_list()], ['', []], 'a file opened in the window of the list closes it')
copen
" A location list filled behind the scenes makes no popup, which nothing would close.
call setloclist(0, [{'text': 'one'}])
lopen
lclose
call setloclist(0, [{'text': 'two'}])
call TEqual(popup_list(), [], 'no popup of a window that is not there')
cfirst
CvEdaDetail
call TEqual(getbufline(winbufnr(popup_list()[0]), 1), ['Lint-[TFIPC-L] Too few instance port connections'], ':CvEdaDetail shows the current entry')
call cavim#eda#close_detail()
call cavim#config_set({'eda': {'detail_popup': 0}})
copen
doautocmd CursorMoved
call TEqual(popup_list(), [], 'eda.detail_popup = 0: no popup')
call cavim#config_set({'eda': {'detail_popup': 1}})
call setqflist([{'filename': '/w/x.sv', 'lnum': 1, 'text': 'not from VCS'}])
doautocmd CursorMoved
call TEqual(popup_list(), [], 'entries without the full text: no popup')
cclose
call setqflist([])
messages clear
CvEdaDetail
call TMatch(execute('messages'), 'CvEdaDetail: the current quickfix entry has no full VCS message', ':CvEdaDetail without an entry says so')

" --- SpyGlass Info hidden, still counted ---------------------------------
let s:rpt = TTestdata('eda_logs/moresimple.rpt')
execute 'SpyGlassReport' fnameescape(s:rpt)
call TEqual(map(getqflist(), 'v:val.type'), ['W', 'W'], 'Info left out by default')
call TEqual(cavim#eda#last_summary(), 'SpyGlass: 0 error(s), 2 warning(s), 2 info (hidden; eda.spyglass_show_info = 1 lists them)', 'Info still counted')
call cavim#config_set({'eda': {'spyglass_show_info': 1}})
execute 'SpyGlassReport' fnameescape(s:rpt)
call TEqual(len(getqflist()), 4, 'eda.spyglass_show_info = 1 lists Info')
call TEqual(cavim#eda#last_summary(), 'SpyGlass: 0 error(s), 2 warning(s), 2 info', 'no hidden note when listed')
call TEqual(getqflist({'title': 1}).title, 'SpyGlass', 'title')

" --- Verdi editor script opens, then raises ------------------------------
let s:tmp = tempname()
call mkdir(s:tmp, 'p')
call writefile(['#!/bin/sh', 'echo "$*" >> ' . shellescape(s:tmp . '/calls')], s:tmp . '/fake vim')
call setfperm(s:tmp . '/fake vim', 'rwxr-xr-x')
call writefile(cavim#verdi#editor_script(s:tmp . '/fake vim', 'GVIM 2'), s:tmp . '/cv-edit.sh')
call system('sh ' . shellescape(s:tmp . '/cv-edit.sh') . ' --servername "GVIM 2" --remote-silent +4 /p/m_leaf.sv')
call TEqual(v:shell_error, 0, 'editor script exits 0')
call TEqual(readfile(s:tmp . '/calls'), ['--servername GVIM 2 --remote-silent +4 /p/m_leaf.sv',
      \ '--servername GVIM 2 --remote-expr cavim#verdi#raise()'], 'opens the file, then raises gvim')
call writefile(['#!/bin/sh', 'exit 3'], s:tmp . '/fake vim')
call system('sh ' . shellescape(s:tmp . '/cv-edit.sh') . ' +1 /p/x.sv')
call TEqual(v:shell_error, 3, 'a failed open is passed on, no raise')
call TEqual(cavim#verdi#raise(), '', 'raise() returns an empty string to --remote-expr')
call TEqual(cavim#verdi#state().raised, 1, 'raise() counted')

call TDone('test_eda_detail')

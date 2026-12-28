" A file of the filelist that is not on disk does not stop a group command
" about other modules, and is named when it does.
execute 'source' fnameescape(expand('<sfile>:p:h') . '/lib.vim')
set nomore hidden noswapfile columns=120
let s:dir = TCopyFixture('group_link')
call writefile(['c2c_pkg.sv', 'arb.sv', 'link_rx.sv', 'c2c_top.sv', 'sys_top.sv', 'tb.sv'], s:dir . '/design.f')
execute 'edit' fnameescape(s:dir . '/c2c_top.sv')
call TTrue(TWaitForServer(), 'server ready')
let s:before = getline(1, '$')
let s:gone = '2 of 6 files not on disk: arb.sv, \.\.\. (:cvproject lists them)'

function! s:export(args) abort
  call cavim#config_set({'test_confirms': [1]})
  let g:cavim_last_confirm_preview = []
  messages clear
  execute 'ExportGroup' a:args
  return join(g:cavim_last_confirm_preview, "\n")
endfunction

let s:preview = s:export('U_LINK_RX.req req')
call TMatch(s:preview, '\n' . substitute(s:gone, ' not', ' of the filelist are not', '') . '\n', 'a note in the preview')
call TMatch(join(getline(1, '$'), "\n"), 'output C2C_PKG::req_flit_t req_flit,', 'and it is done')
call cavim#config_set({'test_confirms': [1]})
ConnectUndo
call TEqual(getline(1, '$'), s:before, 'undone')

" The module of the instance may be in such a file.
call append(11, '    ARB U_ARB ();')
call s:export('U_ARB.req req')
call TMatch(execute('messages'), 'ConnectExport: the module of U_ARB is not there, ' . s:gone, 'its module')
call TTrue(max(map(split(execute('messages'), "\n"), 'strdisplaywidth(v:val)')) < 120, 'in one line')

" Another cause is named as well.
call setline(12, '`define HEAD LINK_RX U_SRC (')
call append(12, ['    `HEAD);'])
call s:export('U_SRC.req req')
call TMatch(execute('messages'), 'incomplete design: .*c2c_top.sv:12: a macro writes what has to be edited; ' . s:gone, 'a macro')
call TDone('test_group_missing')

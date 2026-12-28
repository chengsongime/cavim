" :CvInterface without an instance takes the one under the cursor, and <Tab> offers those of
" the module.  :CvRename of a port says that the nets at it stay.
execute 'source' fnameescape(expand('<sfile>:p:h') . '/lib.vim')
set nomore hidden
let s:dir = TCopyFixture('interface')
let s:file = glob(s:dir . '/*.sv', 0, 1)[0]
execute 'edit' fnameescape(s:file)
call TTrue(TWaitForServer(), 'server ready')

call search('^module m_top')
call search('i_clk')
call TEqual(getcompletion('CvInterface u_', 'cmdline'), ['u_dst', 'u_src'], 'the instances of the module')
call TEqual(getcompletion('CvInterface u_src u_d', 'cmdline'), ['u_dst'], 'the second one')
function! s:keep() abort
  let s:typed = getcmdline()
  return ''
endfunction
cnoremap <expr> <F9> <SID>keep()
call feedkeys(":cvinterface u_s\<Tab>\<F9>\<C-U>\<C-C>", 'xt')
call TEqual(s:typed, 'cvinterface u_src', 'typed in lower case')
call search('^module m_src', 'w')
call TEqual(getcompletion('CvInterface u_', 'cmdline'), [], 'none in a module without')

let s:win = win_getid()
call search('\.i_data (s_data)', 'w')
CvInterface
call TMatch(getline(1), '^ *| u_dst  *| wire', 'the instance around the cursor')
call TEqual(getcompletion('CvInterface u_', 'cmdline'), ['u_dst', 'u_src'], 'from the table too')
messages clear
CvInterface
call TMatch(execute('messages'), 'Put the cursor on an instance, or :cvinterface INST1 \[INST2\]', 'not from the table')
call win_gotoid(s:win)
execute 'buffer' bufnr(s:file)
" Its parameters, above the name, belong to it; what is in front does not.
call append(search('^    m_dst u_dst (', 'w') - 1, ['    m_dst #(', '        .W (1)', '    )'])
silent s/m_dst //
call search('\.W (1)', 'w')
CvInterface
call TMatch(getline(1), '^ *| u_dst  *| wire', 'the cursor on its parameters')
call win_gotoid(s:win)
execute 'buffer' bufnr(s:file)
call search('^    logic s_data', 'w')
messages clear
CvInterface
call TMatch(execute('messages'), 'Put the cursor on an instance, or :cvinterface INST1 \[INST2\]', 'no instance there')

" ── rename ───────────────────────────────────────────────────────────────
call search('output logic \zso_data', 'w')
messages clear
CvRename o_word
call TMatch(execute('messages'), 'Rename: o_data -> o_word, 3 places (this port only: the nets connected to it keep their names)', 'a port')
call TTrue(search('\.o_word (s_data)', 'nw') > 0, 'the net stays')
call search('^    logic \zss_data', 'w')
messages clear
CvRename s_word
call TMatch(execute('messages'), 'Rename: s_data -> s_word, 3 places\n\=$', 'a net')
call TDone('test_interface_cursor')

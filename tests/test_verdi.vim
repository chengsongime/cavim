" Verdi round trip (needs verdi and an X display; skipped otherwise):
" :Verdi starts it on the project, follows the cursor over the Tcl socket,
" and Verdi's external editor sends files back to this Vim server.
execute 'source' fnameescape(expand('<sfile>:p:h') . '/lib.vim')

if !executable('verdi') || empty($DISPLAY) || !has('clientserver')
  call TNote('needs verdi, $DISPLAY and +clientserver')
  call TDone('test_verdi SKIPPED')
endif

let s:dir = TCopyFixture('eda_proj')
execute 'edit' s:dir . '/rtl/m_top.sv'
call cursor(15, 1)
call TTrue(cavim#verdi#open(''), ':Verdi starts')
call TTrue(cavim#verdi#wait(240000), 'Verdi connected and showed the cursor position')
let s:st = cavim#verdi#state()
call TTrue(!empty(s:st.server), 'Vim server name for Verdi -> Vim: ' . s:st.server)
call TMatch(join(readfile(s:st.rc), "\n"), 'editorName = OtherEditor', 'generated rc uses OtherEditor')

call TEqual(cavim#verdi#send('expr {6*7}'), {'ok': 1, 'result': '42'}, 'Tcl round trip')
call TEqual(cavim#verdi#goto(s:dir . '/rtl/m_leaf.sv', 4).result, '1', 'srcShowFile on another file')
call TEqual(cavim#verdi#send('no_such_cmd').ok, 0, 'Tcl errors are reported')

" Verdi -> Vim: Verdi's external editor opens the shown file here.  The
" --remote-silent request arrives as typeahead, which an idle gvim runs at
" once; a running test script has to drain it with feedkeys(..., 'x').
call TEqual(cavim#verdi#send('srcInvokeExtEditor').result, '1', 'Verdi invokes the external editor')
let s:waited = 0
while expand('%:t') !=# 'm_leaf.sv' && s:waited < 20000
  sleep 200m
  call feedkeys('', 'x')
  let s:waited += 200
endwhile
call TEqual([expand('%:t'), line('.')], ['m_leaf.sv', 4], 'Verdi opened m_leaf.sv:4 in this Vim')
let s:waited = 0
while get(cavim#verdi#state(), 'raised', 0) == 0 && s:waited < 10000
  sleep 200m
  let s:waited += 200
endwhile
call TEqual(get(cavim#verdi#state(), 'raised', 0), 1, 'then raised this gvim')
call TMatch(join(readfile(s:st.rc), "\n"), 'name = ".*/verdi/[^/]\+/cv-edit.sh"', 'rc editor is the raising script')

" A second :Verdi reuses the running instance.
call cursor(2, 1)
let s:job = s:st.job
Verdi
call TTrue(cavim#verdi#state().job is s:job, 'same Verdi process reused')

VerdiClose
let s:waited = 0
while cavim#verdi#running() && s:waited < 20000
  sleep 200m
  let s:waited += 200
endwhile
call TFalse(cavim#verdi#running(), ':VerdiClose ends Verdi')

call TDone('test_verdi')

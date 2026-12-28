" Rename around interfaces (Vortex): modports are refused from
" their uses too, a type behind a port is the interface's, signals follow into
" macro arguments, a port of a module only a macro instantiates is renamed, in
" the macro too.
execute 'source' fnameescape(expand('<sfile>:p:h') . '/lib.vim')
set nomore hidden
let s:dir = TCopyFixture('rename_interface')
let s:all = ['BUS_IF.sv', 'OTHER.sv', 'PIPE.sv', 'SINK.sv', 'TOP.sv', 'def.vh']
function! s:text(name) abort
  return join(readfile(s:dir . '/' . a:name), "\n")
endfunction
function! s:texts() abort
  return map(copy(s:all), 's:text(v:val)')
endfunction
" Rename the name at the end of the pattern; the messages and the list shown.
function! s:rename(file, pattern, to, ...) abort
  execute 'edit' fnameescape(s:dir . '/' . a:file)
  call TTrue(TWaitForServer(), 'server ready ' . a:file)
  call cursor(1, 1)
  call TTrue(search(a:pattern) > 0, 'found ' . a:pattern)
  messages clear
  let l:out = execute('LspRename ' . a:to)
  let l:preview = ''
  " The list comes as a notification, it can be later than the edit.
  for l:i in range(a:0 ? 100 : 0)
    let l:b = bufnr('CavimPreview')
    let l:preview = l:b > 0 ? join(getbufline(l:b, 1, '$'), "\n") : ''
    if l:preview =~# a:1 | break | endif
    sleep 50m
  endfor
  silent wall
  return l:out . execute('messages') . l:preview
endfunction

" --- refused, from a use, with the reason --------------------------------------
let s:before = s:texts()
call TMatch(s:rename('SINK.sv', 'BUS_IF\.\zsslave', 'zz_mp'), '`slave` is a modport', 'modport: refused from a port')
call TEqual(s:texts(), s:before, 'refused: nothing changed')

" --- a type behind a port --------------------------------------------------------
call s:rename('SINK.sv', 'port_if\.\zsdata_t', 'nib_t')
call TMatch(s:text('BUS_IF.sv'), 'typedef logic \[3:0\] nib_t;', 'type: declaration in the interface')
call TMatch(s:text('BUS_IF.sv'), 'nib_t data;', 'type: used in the interface')
call TMatch(s:text('SINK.sv'), 'typedef port_if\.nib_t word_t;', 'type: at the port')
call TEqual(s:text('OTHER.sv'), s:before[1], 'type: the one of another module stays')

" --- a signal in macro arguments ------------------------------------------------
call s:rename('BUS_IF.sv', 'logic  \zsreq_valid', 'vld')
call TMatch(s:text('SINK.sv'), '`UNUSED_VAR (port_if\.vld)', 'signal: argument of a macro')
call TMatch(s:text('SINK.sv'), '`DROP (port_if\.vld)', 'signal: argument a macro drops')
call TFalse(join(s:texts(), "\n") =~# 'req_valid', 'signal: no old name left')

" --- a port of a module instantiated by a macro ---------------------------------
let g:cavim.test_confirms = [1]
call s:rename('PIPE.sv', '\] \zsd_in', 'din')
call TMatch(s:text('PIPE.sv'), 'd_out <= din;', 'port: renamed')
call TMatch(s:text('def.vh'), '\.din (src)', 'port: in the macro, too')

" --- an instance, from a use ------------------------------------------------------
let g:cavim.test_confirms = []
call s:rename('TOP.sv', 'assign \zsbus_if\.data', 'zz_if')
call TEqual(filter(split(s:text('TOP.sv'), "\n"), 'v:val =~# "zz_if\\|bus_if"'), ['    BUS_IF zz_if ();',
      \ '    assign zz_if.vld = clk;', "    assign zz_if.data      = 4'h5;", '    SINK u_sink (.clk(clk), .port_if(zz_if), .q(q));',
      \ '    OTHER u_other (.a(zz_if.req_ready), .y(y));'], 'instance: declaration and every use, the port of SINK stays')
call TDone('test_rename_interface')

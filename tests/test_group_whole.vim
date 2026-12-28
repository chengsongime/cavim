" :CvCheckGroup with the full name of a port: an interface
" is one port, bus_out_if or just o, and no group with a prefix.
execute 'source' fnameescape(expand('<sfile>:p:h') . '/lib.vim')
set nomore hidden noswapfile
let s:dir = TCopyFixture('group_whole')
execute 'edit' fnameescape(s:dir . '/top.sv')
call TTrue(TWaitForServer(), 'server ready')
call search('^module top')
let s:before = getline(1, '$')

function! s:report(args) abort
  messages clear
  execute 'CvCheckGroup' a:args
  if bufname('%') !=# 'CavimCheckGroup'
    return execute('messages')
  endif
  let l:lines = getline(1, '$')
  normal q
  return join(filter(l:lines, 'v:val =~# " / " && v:val !~# "clocks"'), "\n")
endfunction

let s:link = '^if  interface bus_if\.master .* / interface bus_if\.slave (0)  connected by link$'
call TMatch(s:report('u_src.bus_out u_dst.bus_in'), s:link, 'prefixes, as before')
call TMatch(s:report('u_src.bus_out_if u_dst.bus_in_if'), s:link, 'full names')
call TMatch(s:report('u_src.bus_out_if u_dst.bus_in'), s:link, 'a full name and a prefix')
call TMatch(s:report('u_src.bus_out u_dst.bus_in_if'), s:link, 'a prefix and a full name')
call TMatch(s:report('u_src.o u_dst.i'),
      \ '^o  interface bus_if\.master .* / interface bus_if\.slave (0)  connected by short_link$', 'o: the interface, not o_err')
call TMatch(s:report('u_src.o u_dst.bus_in_if'), 'not checked: connected to short_link/link', 'two interfaces')
call TMatch(s:report('u_src.raw_out u_dst.raw_in'), '^raw_out  output logic.*(8) / input logic.*(8)$', 'a plain port')
call TMatch(s:report('u_src.cfg_data u_dst.cfg'), '^data  output .*(4) / input .*(4)\_svalid  missing / input',
      \ 'its field in the group of the other end')
call TEqual(len(split(s:report('u_src.cfg u_dst.cfg'), "\n")), 2, 'a group of two, as before')
call TMatch(s:report('u_src.bus_out_i u_dst.bus_in_if'), 'no matching fields at top\.u_src\.bus_out_i', 'no port of that name')

" Wiring still takes a prefix.
messages clear
ConnectGroup u_src.raw_out u_dst.raw_in x
call TMatch(execute('messages'), 'no matching fields', 'ConnectGroup is for groups')
call TMatch(execute('messages'), 'top\.u_src has no ports raw_out_\* (raw_out is one port, .*); its groups: cfg', 'and which groups there are')
call TMatch(execute('messages'), 'top\.u_dst has no ports raw_in_\*', 'on both ends')
messages clear
CvConnectExport u_src.nosuch x
call TMatch(execute('messages'), 'top\.u_src has no ports nosuch_\*; its groups: ', 'export: the same')
call TEqual(getline(1, '$'), s:before, 'nothing written')
call TDone('test_group_whole')

execute 'source' fnameescape(expand('<sfile>:p:h') . '/lib.vim')
set nomore hidden
let s:dir = TCopyFixture('impact_bindings')
execute 'edit' fnameescape(s:dir . '/leaf.sv')
let s:child = bufnr('%')
call TTrue(TWaitForServer(), 'server ready')
sleep 700m
function! s:rows() abort
  return map(getloclist(0), 'v:val.text')
endfunction
CvImpact LEAF
call TEqual(s:rows(), ['SECOND.U_MISSING  MISSING PORT  en input logic'], 'wildcard, shorthand, explicit and ordered opens')
call TEqual(getloclist(0, {'context': 1}).context.total, 4, 'two tops')
lclose
CvImpact! LEAF
call setline(2, '    parameter int N = 2,')
call setline(3, '    parameter int W = 4')
call setline(5, '    input logic en,')
call setline(6, '    input logic [W-1:0] data,')
execute 'edit' fnameescape(s:dir . '/parent.sv')
call TTrue(TWaitForServer(), 'parent ready')
sleep 350m
CvImpact LEAF
call TEqual(getloclist(0, {'context': 1}).context.mode, 'snapshot', 'project baseline usable from parent')
call TEqual(len(filter(s:rows(), 'v:val =~# "REBOUND PORT"')), 2, 'ordered port changed slots')
call TEqual(len(filter(s:rows(), 'v:val =~# "REBOUND PARAM"')), 2, 'ordered parameter changed slots')
call TEqual(len(filter(s:rows(), 'v:val =~# "U_STAR\\|U_NAMED"')), 0, 'reorder does not affect named or wildcard mappings')
call TTrue(getbufvar(s:child, '&modified'), 'child still modified')
call TEqual(getline(1,'$'), readfile(s:dir . '/parent.sv'), 'source unchanged')
call TDone('test_impact_bindings')

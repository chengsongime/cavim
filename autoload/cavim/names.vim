" Names as they are written in RTL.  The server gives an escaped name without its
" backslash (`\scan[0] ` is scan[0]); in the text it needs that and a blank behind it.

if exists('g:autoloaded_cavim_names')
  finish
endif
let g:autoloaded_cavim_names = 1

let s:keywords = {}
for s:word in split('accept_on alias always always_comb always_ff always_latch and assert assign assume automatic before'
      \ . ' begin bind bins binsof bit break buf bufif0 bufif1 byte case casex casez cell chandle checker class clocking'
      \ . ' cmos config const constraint context continue cover covergroup coverpoint cross deassign default defparam'
      \ . ' design disable dist do edge else end endcase endchecker endclass endclocking endconfig endfunction endgenerate'
      \ . ' endgroup endinterface endmodule endpackage endprimitive endprogram endproperty endsequence endspecify endtable'
      \ . ' endtask enum event eventually expect export extends extern final first_match for force foreach forever fork'
      \ . ' forkjoin function generate genvar global highz0 highz1 if iff ifnone ignore_bins illegal_bins implements'
      \ . ' implies import incdir include initial inout input inside instance int integer interconnect interface intersect'
      \ . ' join join_any join_none large let liblist library local localparam logic longint macromodule matches medium'
      \ . ' modport module nand negedge nettype new nexttime nmos nor noshowcancelled not notif0 notif1 null or output'
      \ . ' package packed parameter pmos posedge primitive priority program property protected pull0 pull1 pulldown'
      \ . ' pullup pulsestyle_ondetect pulsestyle_onevent pure rand randc randcase randsequence rcmos real realtime ref'
      \ . ' reg reject_on release repeat restrict return rnmos rpmos rtran rtranif0 rtranif1 s_always s_eventually'
      \ . ' s_nexttime s_until s_until_with scalared sequence shortint shortreal showcancelled signed small soft solve'
      \ . ' specify specparam static string strong strong0 strong1 struct super supply0 supply1 sync_accept_on'
      \ . ' sync_reject_on table tagged task this throughout time timeprecision timeunit tran tranif0 tranif1 tri tri0'
      \ . ' tri1 triand trior trireg type typedef union unique unique0 unsigned until until_with untyped use uwire var'
      \ . ' vectored virtual void wait wait_order wand weak weak0 weak1 while wildcard wire with within wor xnor xor')
  let s:keywords[s:word] = 1
endfor
unlet s:word

" Whether the name can stand in the text as it is.
function! cavim#names#is_plain(name) abort
  return a:name =~# '^\h[[:alnum:]_$]*$' && !has_key(s:keywords, a:name)
endfunction

" The name as RTL has it: an escaped one with its backslash and the blank that ends it.
function! cavim#names#text(name) abort
  return empty(a:name) || cavim#names#is_plain(a:name) ? a:name : '\' . a:name . ' '
endfunction

" A plain name made of it, for a new signal or instance: scan[0] gives scan_0.
function! cavim#names#plain(name) abort
  if cavim#names#is_plain(a:name)
    return a:name
  endif
  let l:name = substitute(substitute(a:name, '[^[:alnum:]_$]\+', '_', 'g'), '\w\zs_$', '', '')
  return l:name =~# '^\h' && !has_key(s:keywords, l:name) ? l:name : 'n_' . l:name
endfunction

" The name that the user gives to a command, with or without its backslash, as the
" server has it.  Empty: it is none.
function! cavim#names#given(text) abort
  let l:name = substitute(trim(a:text), '^\\', '', '')
  return l:name =~# '^\S\+$' ? l:name : ''
endfunction

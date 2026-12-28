" A design that the server cannot elaborate, or not to the end, is answered from
" its source text or in part: every command that shows such an answer says so,
" and why.
execute 'source' fnameescape(expand('<sfile>:p:h') . '/lib.vim')
set nomore columns=200
let s:dir = TCopyFixture('not_elaborated')
execute 'edit' fnameescape(s:dir . '/leaf.sv')
call TTrue(TWaitForServer(), 'server ready')
let s:uri = cavim#lsp#buffer_uri()
for s:i in range(100)
  let s:r = cavim#lsp#execute('lazyverilog.connectInfo', [s:uri, 'lazy'])
  if s:r.ok && type(s:r.result) == v:t_dict && has_key(get(s:r.result, 'modules', {}), 'chip')
    break
  endif
  sleep 100m
endfor
let s:why = 'not elaborated, read from the source text: chip\.g\.u_mid: .*no_such_name'

let g:cavim.test_selects = [0]
messages clear
CvPath
call TMatch(execute('messages'), 'cvpath: the hierarchy is incomplete, .*' . s:why, 'CvPath says why')
let s:idx = cavim#index#get(s:uri, ['leaf'])
call TEqual(len(s:idx.not_elaborated), 1, 'one top')
call TEqual(cavim#index#from_text({'complete': 1}), '', 'an answer without gaps, or of an older server')

" A module whose instances are all known is not called incomplete for another top.
call writefile(['module other_top;', '    alone u_alone ();', 'endmodule', 'module alone;', 'endmodule'], s:dir . '/alone.sv')
call writefile(['alone.sv'], s:dir . '/design.f', 'a')
CvRescan
execute 'edit' fnameescape(s:dir . '/alone.sv')
call search('^module alone')
for s:i in range(100)
  let s:idx = cavim#index#get(cavim#lsp#buffer_uri(), ['alone'])
  if !empty(s:idx) && index(flattennew(map(copy(get(s:idx, 'groups', [])), 'cavim#index#paths(s:idx, v:val)')), 'other_top.u_alone') >= 0 | break | endif
  sleep 100m
endfor
messages clear
CvPath
call TFalse(execute('messages') =~# 'incomplete', 'no warning: ' . execute('messages'))
call TEqual(getreg('"'), 'other_top.u_alone', 'its path')
execute 'edit' fnameescape(s:dir . '/leaf.sv')

call cavim#config_set({'test_selects': [-1, -1], 'test_confirms': [], 'test_inputs': []})
messages clear
call cavim#connect#start('leaf', 'leaf')
call TMatch(execute('messages'), 'Connect: ' . s:why, 'Connect says why')

execute 'edit' fnameescape(s:dir . '/chip.sv')
messages clear
RtlTreeElab
call TMatch(execute('messages'), 'RtlTreeElab: incomplete, chip\.g\.u_mid: .*no_such_name', 'RtlTreeElab says why')
let s:tree = getbufline(bufnr('$'), 1)[0]
call TMatch(s:tree, '^RtlTreeElab.* \[incomplete\] (', 'its title too')
" What is not in it may well exist.
execute bufwinnr(bufnr('$')) . 'wincmd w'
call cavim#config_set({'test_inputs': ['u_leaf']})
normal f
call TMatch(getline(1), '\[u_leaf: 0 hits in an incomplete tree\]', 'a filter does not say that there is none')
wincmd p

" A limit takes minutes to reach: what the server says then.
let s:reply = {'current': {'partial': v:true, 'stopped': 'after 5000000 instances', 'groups': [
      \ {'paths': ['chip.u'], 'module': 'leaf', 'uri': s:uri, 'line': 1, 'params': [], 'ports': [],
      \ 'bindings': [], 'overrides': []}]}, 'project': s:dir}
let s:tops = {'complete': v:false, 'nodes': 9, 'groups': [], 'parents': [], 'uris': [],
      \ 'roots': [{'module_name': 'chip', 'file_uri': s:uri}],
      \ 'unresolved': [{'path': 'chip', 'reason': 'not elaborated: stopped after 5000000 instances'}],
      \ 'not_elaborated': [{'path': 'chip', 'reason': 'stopped after 5000000 instances'}]}
let g:cavim_reply = {}
let s:lsp = tempname() . '/autoload/cavim'
call mkdir(s:lsp, 'p')
call writefile(['function! cavim#lsp#execute(command, args) abort',
      \ '  return {"ok": a:command !=# "lazyverilog.moduleAt", "result": deepcopy(g:cavim_reply)}', 'endfunction'], s:lsp . '/lsp.vim')
execute 'source' fnameescape(s:lsp . '/lsp.vim')
let g:cavim_reply = s:reply
messages clear
CvImpact leaf
call TMatch(execute('messages'), '\[partial\]: the elaboration stopped after 5000000 instances', 'CvImpact names the limit')
messages clear
CvImpact! leaf
call TMatch(execute('messages'), 'baseline unchanged (stopped after 5000000 instances)', 'and so does its baseline')
messages clear
CvUpdate leaf
call TMatch(execute('messages'), 'CvUpdate: the elaboration stopped after 5000000 instances, nothing changed', 'CvUpdate names the limit')
let g:cavim_reply = s:tops
execute 'edit' fnameescape(s:dir . '/leaf.sv')
call cavim#index#invalidate()
messages clear
CvPath
call TMatch(execute('messages'), 'no instance of leaf .*; not elaborated, .*: chip: stopped after 5000000 instances', 'CvPath names the limit')
call TDone('test_not_elaborated')

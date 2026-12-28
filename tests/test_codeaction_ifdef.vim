" Code actions on code with `ifdef blocks.  The server parses with the
" project's defines only; ports and connections under an undefined macro are
" invisible to it.  AutoInst leaves the lines of an instance that has all its
" ports; an instance on one line it writes anew.  The client asks before
" applying any code-action edit that deletes `ifdef/`else/`endif lines.
execute 'source' fnameescape(expand('<sfile>:p:h') . '/lib.vim')

" The AutoInst action on line a:lnum.  The server offers it once it has
" indexed the instance's module, which takes longer on a loaded machine:
" ask again for up to 15 s.
function! s:autoinst_action(lnum) abort
  for l:i in range(75)
    let l:reply = cavim#lsp#rpc('textDocument/codeAction', {
          \ 'textDocument': {'uri': cavim#lsp#buffer_uri()},
          \ 'range': {'start': {'line': a:lnum - 1, 'character': 0},
          \           'end': {'line': a:lnum - 1, 'character': 10}},
          \ 'context': {'diagnostics': []}}, {'handleError': 0})
    for l:a in get(l:reply, 'result', []) is v:null ? [] : get(l:reply, 'result', [])
      if get(l:a, 'title', '') =~# '^AutoInst'
        return l:a
      endif
    endfor
    sleep 200m
  endfor
  return {}
endfunction

let s:dir = TCopyFixture('codeaction_ifdef')

" ---- instance with an `ifdef'd connection: confirm, default keeps it --------
execute 'edit' s:dir . '/top.sv'
call TTrue(TWaitForServer(), 'server ready')
sleep 1500m
let s:orig = getline(1, '$')
let s:lnum = search('u_sub', 'n')
let s:act = s:autoinst_action(s:lnum)
call TEqual(get(s:act, 'title', ''), 'AutoInst: expand sub', 'AutoInst offered (dbg port invisible)')
call TEqual(cavim#codeaction#dropped_directives(s:act.edit), [], 'the server keeps the `ifdef block')
unlet! g:cavim_last_confirm
call cavim#codeaction#execute(s:act, s:lnum, s:lnum)
call TEqual(getline(1, '$'), s:orig, 'the instance is as it was')
call TFalse(exists('g:cavim_last_confirm'), 'nothing to ask')

" An edit that writes the list without the block, as of an older server.
let s:list = ['  sub u_sub (', '    .clk  (clk),', '    .rst_n(rst_n),', '    .din  (a),', '    .dout (b)', '  );', '']
let s:act = {'title': 'AutoInst: expand sub', 'edit': {'changes': {cavim#lsp#buffer_uri(): [{'newText': join(s:list, "\n"), 'range': {
      \ 'start': {'line': s:lnum - 1, 'character': 0}, 'end': {'line': search('^  );', 'n'), 'character': 0}}}]}}}
call TEqual(map(cavim#codeaction#dropped_directives(s:act.edit), 'v:val[1]'),
      \ ['`ifdef HAS_DBG', '`endif'], 'the edit drops the `ifdef block')

let g:cavim.test_confirms = [0]
call TEqual(cavim#codeaction#execute(s:act, s:lnum, s:lnum), 0, 'Cancel: nothing applied')
call TEqual(getline(1, '$'), s:orig, 'Cancel keeps the instance as it was')
call TMatch(g:cavim_last_confirm, '`ifdef HAS_DBG', 'confirmation names the directive')
call TMatch(g:cavim_last_confirm, 'define', 'confirmation says how to define the macro')

let g:cavim.test_confirms = [1]
call TTrue(cavim#codeaction#execute(s:act, s:lnum, s:lnum), 'Apply anyway: applied')
call TFalse(join(getline(1, '$'), "\n") =~# '`ifdef', 'applied edit is the server''s')
call TEqual(g:cavim.test_confirms, [], 'one confirmation used')

" ---- no directives in the way: no question ----------------------------------
execute 'edit' s:dir . '/top2.sv'
sleep 800m
let s:lnum = search('u_sub', 'n')
let s:act = s:autoinst_action(s:lnum)
call TTrue(has_key(s:act, 'edit'), 'AutoInst offered on the empty instance')
unlet! g:cavim_last_confirm
let g:cavim.test_confirms = []
call TTrue(cavim#codeaction#execute(s:act, s:lnum, s:lnum), 'applied without asking')
call TFalse(exists('g:cavim_last_confirm'), 'no confirmation for a plain instance')
call TMatch(join(getline(1, '$'), "\n"), '\.din(din)', 'instance expanded')
unlet g:cavim.test_confirms

" ---- a macro named like a directive, in capitals, is none, whatever 'ignorecase' says
call append(line('$'), ['`ENDIF', '`endif'])
let s:last = line('$')
let s:edit = {'changes': {cavim#lsp#buffer_uri(): [{'newText': '', 'range': {
      \ 'start': {'line': s:last - 2, 'character': 0}, 'end': {'line': s:last - 1, 'character': 6}}}]}}
set ignorecase
call TEqual(map(cavim#codeaction#dropped_directives(s:edit), 'v:val[1]'), ['`endif'], '`ENDIF is a macro')
set noignorecase
undo

" ---- the macro defined in lazyverilog.toml: the port is visible --------------
let s:dir2 = TCopyFixture('codeaction_ifdef_defined')
execute 'cd' fnameescape(s:dir2)
execute 'edit' s:dir2 . '/sub.sv'
call TTrue(TWaitForServer(), 'server ready (defined)')
sleep 1500m
let s:dbg = search('\<dbg\>', 'n')
let s:reply = cavim#lsp#rpc('textDocument/hover', {
      \ 'textDocument': {'uri': cavim#lsp#buffer_uri()},
      \ 'position': {'line': s:dbg - 1, 'character': match(getline(s:dbg), '\<dbg\>')}},
      \ {'handleError': 0})
call TMatch(string(get(s:reply, 'result', '')), 'port', 'with [design] define the `ifdef port has hover')

call TDone('test_codeaction_ifdef')

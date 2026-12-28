" Code actions — textDocument/codeAction and AutoInst execution.
execute 'source' fnameescape(expand('<sfile>:p:h') . '/lib.vim')

let s:dir = TCopyFixture('codeaction')
execute 'edit' s:dir . '/m_top.sv'
call TTrue(TWaitForServer(), 'server ready')
sleep 400m

let s:lnum = search('u_leaf', 'n')
call TTrue(s:lnum > 0, 'found instance line')
let s:uri = cavim#lsp#buffer_uri()
let s:reply = cavim#lsp#rpc('textDocument/codeAction', {
      \ 'textDocument': {'uri': s:uri},
      \ 'range': {'start': {'line': s:lnum - 1, 'character': 0},
      \           'end': {'line': s:lnum - 1, 'character': 20}},
      \ 'context': {'diagnostics': []}}, {'handleError': 0})
let s:actions = get(s:reply, 'result', [])
let s:titles = map(copy(s:actions), 'v:val.title')
call TTrue(index(s:titles, 'AutoInst: expand m_leaf') >= 0, 'AutoInst action offered')
call TTrue(index(s:titles, 'AutoWire: declare missing signals') >= 0, 'AutoWire action offered')
call TTrue(index(s:titles, 'Insert always_ff block') >= 0, 'snippet action offered')

let s:autoinst = {}
for s:a in s:actions
  if s:a.title ==# 'AutoInst: expand m_leaf'
    let s:autoinst = s:a
  endif
endfor
call TTrue(has_key(s:autoinst, 'edit'), 'AutoInst action carries an edit')
call TTrue(cavim#codeaction#execute(s:autoinst, s:lnum, s:lnum), 'AutoInst executed')
let s:text = join(getline(1, '$'), "\n")
call TMatch(s:text, 'm_leaf u_leaf(', 'instance expanded')
call TMatch(s:text, '\.i_clk(i_clk)', 'port i_clk connected')
call TMatch(s:text, '\.o_out(o_out)', 'port o_out connected')

" A new block with the cursor inside another one goes behind it.
function! s:insert_at(lnum, kind) abort
  call cavim#lsp#wait_parsed(bufnr('%'), 10000)
  let l:pos = {'line': a:lnum - 1, 'character': 0}
  let l:reply = cavim#lsp#rpc('textDocument/codeAction', {'textDocument': {'uri': s:uri},
        \ 'range': {'start': l:pos, 'end': l:pos}, 'context': {'diagnostics': []}}, {'handleError': 0})
  let l:action = filter(copy(get(l:reply, 'result', [])), 'v:val.title ==# "Insert always_' . a:kind . ' block"')
  call cavim#codeaction#execute(l:action[0], a:lnum, a:lnum)
endfunction
let s:body = ['module m_top (', '    input  logic clk,', '    output logic q', ');', '    logic nxt_q;', '    always_comb begin',
      \ '        nxt_q = 1''b0;', '    end', '    assign q = nxt_q;', 'endmodule']
for [s:at, s:kind, s:behind, s:what] in [[8, 'ff', 8, 'on its end'], [7, 'comb', 8, 'in the middle'], [6, 'ff', 5, 'on its first line: above'],
      \ [9, 'ff', 8, 'on an assign: above']]
  silent %delete _
  call setline(1, s:body)
  call s:insert_at(s:at, s:kind)
  let s:new = getline(1, '$')
  let s:from = match(s:new, '^\s*always_' . s:kind, s:behind)
  let s:left = s:new[: s:behind - 1] + s:new[s:behind + len(s:new) - len(s:body) :]
  call TTrue(len(s:new) > len(s:body), s:what . ': inserted')
  call TEqual(s:left, s:body, s:what . ': the other block stays whole')
  call TMatch(getline('.'), s:kind ==# 'ff' ? '^\s*if (.*) begin$' : '^\s*always_comb begin$', s:what . ': the cursor is in the block')
  call TTrue(line('.') > s:from && line('.') <= s:from + 2, s:what . ': in the new one')
endfor
call TDone('test_codeaction')

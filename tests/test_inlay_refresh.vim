" Inlay hints follow an edit (format, rename, code action)
" right away, without waiting for CursorHold; a reply for older text is
" dropped (patch lsp/0004); with hints off nothing is asked.
execute 'source' fnameescape(expand('<sfile>:p:h') . '/lib.vim')

let s:dir = TCopyFixture('interface')
execute 'edit' s:dir . '/m_top.sv'
call TTrue(TWaitForServer(), 'server ready')
call TTrue(cavim#inlay#enabled(), 'inlay hints on by default')
call TTrue(exists('#cavim#TextChanged#*.sv'), 'TextChanged refresh installed')
set updatetime=60000

let s:types = ['LspInlayHintsType', 'LspInlayHintsParam']
function! s:wait(cond, ms) abort
  let l:t = reltime()
  while !eval(a:cond) && reltimefloat(reltime(l:t)) * 1000 < a:ms
    sleep 20m
  endwhile
  return eval(a:cond)
endfunction

" Text of the hint on the line of pattern pat that says "ports", or ''.
function! s:ports_hint(pat) abort
  let l:lnum = search(a:pat, 'n')
  for l:p in prop_list(l:lnum, {'types': s:types})
    if get(l:p, 'text', '') =~# 'ports'
      return trim(l:p.text)
    endif
  endfor
  return ''
endfunction

" first hints: the modules instantiated are read after the first question, the
" server says when to ask again (workspace/inlayHint/refresh)
call TTrue(s:wait('s:ports_hint("^\\s*m_dst u_dst") !=# ""', 5000), 'hints shown')
call TEqual(s:ports_hint('^\s*m_dst u_dst'), '3/3 ports', 'u_dst: 3/3 ports')

" an edit the old hints cannot follow (text properties only move with the
" text): drop one u_dst connection, so its hint must become 2/3
let s:at = search('^\s*\.i_data\s*(s_data)', 'n')
call deletebufline('%', s:at)
doautocmd <nomodeline> TextChanged
call TTrue(s:wait('s:ports_hint("^\\s*m_dst u_dst") ==# "2/3 ports"', 3000),
      \ 'after the edit, without CursorHold: ' . s:ports_hint('^\s*m_dst u_dst'))
call TTrue(s:wait('get(b:, "cavim_inlay_tick", -1) == b:changedtick', 3000), 'refreshed for this text')

" a reply for older text is dropped; an empty one for the current text clears
let s:srv = cavim#lsp#server()
let s:before = prop_list(1, {'end_lnum': -1, 'types': s:types})
call lsp#inlayhints#InlayHintsReply(s:srv, [], {}, bufnr('%'), b:changedtick - 1)
call TEqual(prop_list(1, {'end_lnum': -1, 'types': s:types}), s:before, 'stale reply ignored')
call lsp#inlayhints#InlayHintsReply(s:srv, [], {}, bufnr('%'), b:changedtick)
call TEqual(prop_list(1, {'end_lnum': -1, 'types': s:types}), [], 'empty reply for the current text clears')

" a buffer that is gone when its refresh comes up: nothing to do, no error
execute 'edit' s:dir . '/gone.sv'
let s:gone = bufnr('%')
call TTrue(TWaitForServer(), 'second file attached')
buffer #
call lsp#inlayhints#LspInlayHintsUpdateNow(s:gone)
let s:timer = getbufvar(s:gone, 'LspInlayHintsTimer', -1)
call TTrue(s:timer != -1, 'refresh of the other buffer scheduled')
execute 'bwipeout!' s:gone
let v:errmsg = ''
call TTrue(s:wait('empty(timer_info(s:timer))', 3000), 'its time came')
call TEqual(v:errmsg, '', 'no error for the wiped buffer')

" hints off: an edit asks nothing and shows nothing
call LspOptionsSet({'showInlayHints': v:false})
call TFalse(cavim#inlay#enabled(), 'off')
call append(0, ['// four'])
doautocmd <nomodeline> TextChanged
call TEqual(get(b:, 'cavim_inlay_timer', -1), -1, 'off: no refresh scheduled')
call TTrue(b:changedtick != get(b:, 'cavim_inlay_tick', -1), 'off: not refreshed')
sleep 1500m
call TEqual(prop_list(1, {'end_lnum': -1, 'types': s:types}), [], 'off: no hints')

call TDone('test_inlay_refresh')

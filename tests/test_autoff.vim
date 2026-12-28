" AutoFF / AutoFF All — preview payload, preview text, cancel, apply, idempotence.
execute 'source' fnameescape(expand('<sfile>:p:h') . '/lib.vim')

let s:dir = TCopyFixture('autoff')
execute 'edit' s:dir . '/m_top.sv'
call TTrue(TWaitForServer(), 'server ready')
sleep 400m
let s:uri = cavim#lsp#buffer_uri()
let s:count_l0 = search('r_count, w_count', 'n') - 1

function! s:count(pat) abort
  return len(filter(getline(1, '$'), 'v:val =~# a:pat'))
endfunction

" --- server preview payload -------------------------------------------------
let s:res = cavim#lsp#execute('lazyverilog.autoffPreview', [s:uri, s:count_l0])
call TTrue(s:res.ok, 'autoffPreview ok')
let s:pairs = get(s:res.result, 'pairs', [])
call TEqual(len(s:pairs), 1, 'one pair on r_count line')
call TEqual(get(get(s:pairs, 0, {}), 'dst', ''), 'r_count', 'register is r_count')
call TEqual(get(get(s:pairs, 0, {}), 'src', ''), 'w_count', 'source is w_count')

let s:lines = cavim#codeaction#autoff_preview_lines(s:res.result, 'T')
call TTrue(index(s:lines, "    r_count <= '0;") >= 0, 'preview shows reset assignment')
call TTrue(index(s:lines, '    r_count <= w_count;') >= 0, 'preview shows capture assignment')

" --- cancel leaves the buffer alone ----------------------------------------
let s:before = getline(1, '$')
let g:cavim.test_confirms = [0]
call TEqual(cavim#codeaction#autoff_preview([s:uri, s:count_l0]), 0, 'cancel returns 0')
call TEqual(getline(1, '$'), s:before, 'cancel changes nothing')
call TEqual(get(g:, 'cavim_last_confirm', ''), 'Apply AutoFF changes?', 'confirm was asked')
call TEqual(winnr('$'), 1, 'preview window closed after cancel')

" --- apply ------------------------------------------------------------------
let g:cavim.test_confirms = [1]
call TEqual(cavim#codeaction#autoff_preview([s:uri, s:count_l0]), 1, 'apply returns 1')
call TEqual(s:count("^\\s*r_count <= '0;"), 1, 'reset assignment inserted once')
call TEqual(s:count('^\s*r_count <= w_count;'), 1, 'capture assignment inserted once')
" reset assignment must land in the if-branch, capture in the else-branch
let s:l_reset = search("r_count <= '0;", 'n')
let s:l_else = search('end else begin', 'n')
let s:l_cap = search('r_count <= w_count;', 'n')
call TTrue(s:l_reset < s:l_else && s:l_else < s:l_cap, 'assignments in correct branches')

" --- second run is a no-op --------------------------------------------------
let g:cavim.test_confirms = [1]
call TEqual(cavim#codeaction#autoff_preview([s:uri, search('r_count, w_count', 'n') - 1]), 0,
      \ 'second AutoFF inserts nothing')
call TEqual(s:count('^\s*r_count <= w_count;'), 1, 'no duplicate capture assignment')

" --- AutoFF All: r_valid (declared source-first) is added, r_flag untouched ----
let g:cavim.test_confirms = [1]
call TEqual(cavim#codeaction#autoff_all_preview([s:uri]), 1, 'AutoFF All applied')
call TEqual(s:count("^\\s*r_valid <= '0;"), 1, 'r_valid reset inserted')
call TEqual(s:count('^\s*r_valid <= w_valid;'), 1, 'r_valid capture inserted')
call TEqual(s:count("^\\s*r_flag <= '0;"), 1, 'r_flag reset not duplicated')
call TEqual(s:count('^\s*r_flag <= w_flag;'), 1, 'r_flag capture not duplicated')
call TEqual(s:count("^\\s*r_count <= '0;"), 1, 'r_count still once')

" --- code-action menu offers AutoFF on a register declaration -----------------
let s:l = search('r_flag, w_flag', 'n')
let s:reply = cavim#lsp#rpc('textDocument/codeAction', {
      \ 'textDocument': {'uri': s:uri},
      \ 'range': {'start': {'line': s:l - 1, 'character': 0},
      \           'end': {'line': s:l - 1, 'character': 5}},
      \ 'context': {'diagnostics': []}}, {'handleError': 0})
let s:titles = map(copy(get(s:reply, 'result', [])), 'v:val.title')
call TNote('actions on decl: ' . string(s:titles))
call TTrue(len(filter(copy(s:titles), 'v:val =~# "AutoFF"')) >= 1, 'AutoFF action offered')

call TDone('test_autoff')

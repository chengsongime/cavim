" Format on save where blanks around the comment of an `endif change, or the
" code behind a directive gets a line of its own: no directive goes, so the
" file is formatted.  An edit that does take one away is still refused.
execute 'source' fnameescape(expand('<sfile>:p:h') . '/lib.vim')
set nomore
let s:dir = TCopyFixture('format_directives')
execute 'edit' fnameescape(s:dir . '/ram.v')
call TTrue(TWaitForServer(), 'server ready')
call cavim#lsp#wait_parsed(bufnr('%'))
let s:uri = cavim#lsp#buffer_uri()
let s:orig = getline(1, '$')
function! s:words() abort
  return filter(split(join(getline(1, '$')), '\%(`\w\+\)\zs\|\s\+\|\ze`'), 'v:val =~# "^`"')
endfunction
let s:directives = s:words()
call TEqual(len(s:directives), 13, 'directives of the fixture')

" What an edit from line first to last (new text for them) takes away.
function! s:dropped(first, last, new) abort
  return map(cavim#codeaction#dropped_directives({'changes': {s:uri: [{'newText': a:new, 'range': {
        \ 'start': {'line': a:first - 1, 'character': 0}, 'end': {'line': a:last, 'character': 0}}}]}}), 'v:val[1]')
endfunction
call TEqual(s:dropped(4, 4, "`endif //def MONITOR\n"), [], 'a blank before the comment')
call TEqual(s:dropped(7, 7, "`endif // SYNTHESIS\n"), [], 'a blank in the comment')
call TEqual(s:dropped(9, 9, "`ifndef TWO\n  wire z;\n"), [], 'the code behind a directive')
call TEqual(s:dropped(4, 4, ''), ['`endif//def MONITOR'], 'a deleted `endif')
call TEqual(s:dropped(2, 7, "wire m;\n"), ['`ifdef  MONITOR', '`endif//def MONITOR', '`ifndef SYNTHESIS',
      \ '`endif  //SYNTHESIS'], 'two deleted blocks')
call TEqual(s:dropped(2, 2, "`ifdef MONITOR_B\n"), ['`ifdef  MONITOR'], 'another macro')
call TEqual(s:dropped(7, 7, "`endif //SYNTH\n"), ['`endif  //SYNTHESIS'], 'another comment')
call TEqual(s:dropped(9, 9, "wire z;\n"), ['`ifndef TWO wire z;'], 'a directive with code behind it')

call append(0, '// touched')
silent write
call TEqual(getline(1, '$'), readfile(s:dir . '/ram.v'), 'saved')
call TMatch(join(getline(1, '$'), "\n"), '\n`endif //def MONITOR\n', 'format on save is applied')
call TMatch(join(getline(1, '$'), "\n"), '\n`ifndef TWO\n *wire z;\n`else\n', 'also to code behind a directive')
call TEqual(s:words(), s:directives, 'every directive is there')
call TDone('test_format_directives')

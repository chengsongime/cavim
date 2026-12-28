" :Format and format on save leave the cursor on the same character and on the
" same row of its window, in every window with the file: a format moves only
" blanks, but one long run of one-line instances is one changed part, and the
" cursor kept its line number in it.
execute 'source' fnameescape(expand('<sfile>:p:h') . '/lib.vim')
set nomore lines=40 columns=120
let s:dir = tempname()
call mkdir(s:dir, 'p')
call writefile(['[format]', 'enable_format_on_save = true'], s:dir . '/lazyverilog.toml')
let s:text = ['module m(input clk);', 'wire   n;  // é']
      \ + map(range(60), '"sub  u" . v:val . " (.clk(clk),   .a(a" . v:val . "),.b(b), .q());"')
      \ + ['', '', '', 'assign   y=d;', 'always @(posedge clk) begin if(x) q<=a; else q<=0;   ', 'end', 'endmodule']
call writefile(s:text, s:dir . '/m.sv')
execute 'edit' fnameescape(s:dir . '/m.sv')
call TTrue(TWaitForServer(), 'server ready')

function! s:rest() abort
  return strpart(getline('.'), col('.') - 1)
endfunction
" [what the cursor goes on, what it should be on afterwards]
let s:cases = [['u30\zs ', '^('], ['\<u30\>', '^u30\>'], ['(a30)\zs', '^,$'], ['clk),   \.a(\zsa30', '^a30)'], ['\zsé$', '^é$'],
      \ ['y=\zsd;', '^d;'], ['else \zsq', '^q *<= 0;'], ['\zsbegin if', '^begin$'], ['^\zsmodule', '^module m(']]
for s:how in ['call cavim#format("full", 1, line("$"))', 'write!']
  for [s:from, s:to] in s:cases
    call cursor(1, 1)
    call search(s:from, 'cW')
    let s:row = winline()
    silent execute s:how
    call TMatch(s:rest(), s:to, s:how . ' from ' . s:from)
    call TTrue(winline() == s:row || line('w0') == 1 || line('w$') == line('$'), 'its row in the window')
    call TTrue(len(getline(1, '$')) > 200, 'formatted')
    silent undo
    call TEqual(getline(1, '$'), s:text, 'undone')
  endfor
endfor

" In front of the text of a line it stays there, on an empty line, too.
call cursor(search('^always'), 1)
call setline('.', '    ' . getline('.'))
call cursor(line('.'), 1)
call cavim#format('full', 1, line('$'))
call TEqual([getline('.') =~# '^  always', col('.')], [1, 1], 'in the first column')
silent undo
call cursor(search('^$'), 1)
call cavim#format('full', 1, line('$'))
call TEqual([getline('.'), getline(line('.') + 1)], ['', '  assign y = d;'], 'on the empty line')
silent undo

" Two windows, and a format from another one.
call cursor(search('u10 '), 1)
let s:one = win_getid()
split
call cursor(search('u40 '), 1)
let s:two = win_getid()
call cavim#format('full', 1, line('$'))
call TMatch(getline('.'), '^  sub u40\>', 'this window')
call win_gotoid(s:one)
call TMatch(getline('.'), '^  sub u10\>', 'the other one')
only
silent undo

" Lines for another text than the one that is there are not applied.
let s:r = cavim#lsp#execute('lazyverilog.format', [cavim#lsp#buffer_uri(), 'full', 0, 0, 'lines'])
call append(0, '// new')
let s:now = getline(1, '$')
call TEqual(cavim#lsp#apply_lines(bufnr('%'), s:r.result.hunks, s:r.result.count), -1, 'the text has another line now')
call TEqual(getline(1, '$'), s:now, 'nothing done')
call TMatch(execute('messages'), 'Format: the text has changed since', 'and it says so')
call TDone()

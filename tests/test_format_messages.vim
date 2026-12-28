" :Format says why it did nothing: a refusal names the line, a buffer that
" cannot be changed or has no name is no error of the server's, and a save
" whose format request failed is not silent.
execute 'source' fnameescape(expand('<sfile>:p:h') . '/lib.vim')

function! s:messages() abort
  return filter(split(execute('messages'), "\n"), 'v:val =~# "Cavim\\|lazyverilog\\|^E\\d"')
endfunction

let s:dir = TCopyFixture('format')
call writefile(['module m;', 'assign   b=a ;', 'initial $display("abc);', 'assign  z=1;', 'endmodule'],
      \ s:dir . '/bad.sv')
call writefile(['module m;', 'assign   b=a ;', 'endmodule'], s:dir . '/plain.sv')

" ---- refused -------------------------------------------------------------------
execute 'edit' fnameescape(s:dir . '/bad.sv')
call TTrue(TWaitForServer(), 'server ready')
let s:before = getline(1, '$')
messages clear
call TEqual(cavim#format('full', 1, line('$')), 0, 'a file with an unterminated string is not formatted')
call TEqual(getline(1, '$'), s:before, 'its text is unchanged')
let s:got = s:messages()
call TEqual(len(s:got), 1, 'one message: ' . string(s:got))
call TMatch(get(s:got, 0, ''), '\[Cavim\] Format: .*unterminated string at line 3', 'it names the reason and the line')

" ---- not modifiable ------------------------------------------------------------
execute 'edit' fnameescape(s:dir . '/plain.sv')
setlocal nomodifiable
messages clear
let s:thrown = ''
try
  Format
catch
  let s:thrown = v:exception
endtry
call TEqual(s:thrown, '', 'no exception in a nomodifiable buffer')
call TEqual(s:messages(), ['[Cavim] Format: buffer is not modifiable'], 'message for a nomodifiable buffer')
setlocal modifiable
messages clear
Format
call TEqual(getline(2), '    assign b = a;', 'the same buffer is formatted once it may be changed')
call TEqual(s:messages(), [], 'and nothing is said')
messages clear
Format
call TEqual(s:messages(), ['[Cavim] Format: no changes'], 'a formatted file has no changes')
silent write

" ---- no name -------------------------------------------------------------------
enew!
setfiletype systemverilog
call setline(1, ['module  q ;', 'assign a=b;', 'endmodule'])
messages clear
Format
call TEqual(s:messages(), ['[Cavim] Format: save the buffer under a name first'], 'message for an unnamed buffer')
call TEqual(getline(1), 'module  q ;', 'the unnamed buffer is unchanged')
bwipeout!

" ---- a save whose request failed -------------------------------------------------
execute 'edit' fnameescape(s:dir . '/plain.sv')
call TTrue(TWaitForServer(), 'server ready')
call setline(2, 'assign   b=a ;')
function! cavim#lsp#rpc(method, params, ...) abort
  return {'error': {'message': a:method . ' timed out after 30000 ms'}}
endfunction
messages clear
write
call TEqual(readfile(s:dir . '/plain.sv')[1], 'assign   b=a ;', 'the file is saved as it is')
call TEqual(filter(s:messages(), 'v:val =~# "Cavim"'),
      \ ['[Cavim] Saved without formatting or AutoArg: textDocument/willSaveWaitUntil timed out after 30000 ms'],
      \ 'the save says that it was not formatted')

call TDone('test_format_messages')

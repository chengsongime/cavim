" What Vim's own Verilog settings and keys get wrong here: the filter of the file
" dialogs, the width and the leader of typed comments, CTRL-Space in other files
" and a message of the server that has lines.
execute 'source' fnameescape(expand('<sfile>:p:h') . '/lib.vim')
let s:dir = TCopyFixture('ftplugin_width')

" --- the file dialogs -----------------------------------------------------------
for s:f in ['m.sv', 'm.v']
  execute 'edit' fnameescape(s:dir . '/' . s:f)
  call TEqual(split(b:browsefilter, "\n")[0], "SystemVerilog (*.sv *.svh *.v *.vh)\t*.sv;*.svh;*.v;*.vh", s:f . ': the dialog shows .sv files')
  call TMatch(b:browsefilter, "\nFile lists (\\*\\.f)\t\\*\\.f\nAll Files (\\*)\t\\*\n$", s:f . ': and can show the others')
endfor
bwipeout
let g:mine = "Mine\t*.x\n"
augroup t_browse
  autocmd BufReadPre *.v let b:browsefilter = g:mine
augroup END
execute 'edit' fnameescape(s:dir . '/m.v')
call TEqual(b:browsefilter, g:mine, 'a filter of the user stays')
autocmd! t_browse

" --- typed comments ---------------------------------------------------------------
let s:text = '/// ' . repeat('word ', 30) . 'end'
function! s:typed(file) abort
  silent! %bwipeout!
  execute 'edit' fnameescape(a:file)
  call feedkeys('ggO' . s:text . "\<Esc>", 'xt')
  return getline(1, search('^module') - 1)
endfunction
for s:f in ['m.sv', 'm.v']
  let s:lines = s:typed(s:dir . '/' . s:f)
  call TEqual(len(s:lines), 2, s:f . ': broken once')
  call TTrue(len(s:lines[0]) > 90 && len(s:lines[0]) <= 100, s:f . ': at the 100 columns of the project, not at 78: ' . len(s:lines[0]))
  call TMatch(s:lines[1], '^/// word', s:f . ': goes on with ///')
endfor
call writefile(['[design]'], s:dir . '/lazyverilog.toml')
let s:lines = s:typed(s:dir . '/m.sv')
call TEqual([len(s:lines), &textwidth], [3, 78], 'a project without column_limit: as before')
call writefile(['[format]', 'column_limit = 100'], s:dir . '/lazyverilog.toml')
set textwidth=60
execute 'edit!' fnameescape(s:dir . '/m.sv')
call TEqual(&textwidth, 60, 'the width of the user stays')
set textwidth=0
call feedkeys("ggO// one\<CR>two\<Esc>", 'xt')
call TTrue(getline(1) ==# '// one', 'a // comment is one still')
edit!

" --- CTRL-Space ----------------------------------------------------------------------
call TMatch(maparg('<C-@>', 'i'), 'cavim#complete#ask', 'an RTL file: completion')
call feedkeys("ggOtyped last\<Esc>", 'xt')
edit!
execute 'edit' fnameescape(s:dir . '/lazyverilog.toml')
call feedkeys("Go\<C-@>a\<C-Space>b\<Esc>", 'xt')
call TEqual(getline('$'), 'ab', 'any other file: nothing, not the text typed last')
edit!

" --- a message of the server ------------------------------------------------------------
function! s:said(message) abort
  messages clear
  let g:cavim_last_notify = ''
  call cavim#lsp#on_show_message({}, {'params': {'type': 2, 'message': a:message}})
  while empty(g:cavim_last_notify)
    sleep 10m
  endwhile
  return filter(split(execute('messages'), "\n"), 'v:val !~? "maintainer\\|维护者"')
endfunction
call TEqual(s:said("lazyverilog.toml value error(s):\n  [lint.statement].regisfalse: unknown key, ignored (line 92)"),
      \ ['[Cavim] lazyverilog.toml value error(s): [lint.statement].regisfalse: unknown key, ignored (line 92)'], 'one error: one line')
call TEqual(s:said("two:\n  a\n  b"), ['[Cavim] two:', '  a', '  b'], 'more of them: a line for each')
call TDone()

" That a project has no lazyverilog.toml is said without a "Press ENTER", also when
" a command that has a line on the screen is still running.
execute 'source' fnameescape(expand('<sfile>:p:h') . '/lib.vim')
call TInTerminal(expand('<sfile>:p'), 40, 130)
if has('vim_starting')
  " As a typed command: in a script a second :echo takes the place of the first.
  execute 'autocmd VimEnter * ++once call timer_start(0, {-> feedkeys(":source '
        \ . fnameescape(expand('<sfile>:p')) . '\<CR>", "nt")})'
  finish
endif
let s:dir = TCopyFixture('implicit')
call mkdir(s:dir . '/.git')
execute 'edit' fnameescape(s:dir . '/rtl/m_top.sv')
redraw
" After a warning a message goes below what is there (cavim#ui#echo()).
call cavim#ui#echo('a warning', 'WarningMsg')
redraw
echo 'the line of a command'
call cavim#toml#tell(bufnr('%'))
let s:rows = map(range(1, &lines), {_, r -> join(map(range(1, 60), {_, c -> screenstring(r, c)}), '')})
call TMatch(s:rows[-1], '^\[Cavim\] no lazyverilog.toml', 'told, on the last line')
call TEqual(filter(copy(s:rows), 'v:val =~# "the line of a command"'), [], 'and not below another one: that asks for a key')
call TDone('test_no_toml_prompt')

" Typed indentation follows the project's formatter setting
" [format] default_indent_level_inside_outmost_block.  Without a
" lazyverilog.toml module bodies get one level (upstream's default); with the
" recommended toml (templates/lazyverilog.toml, value 0) <CR>, gg=G, = on a
" selection and :Format all keep them in column 0.
execute 'source' fnameescape(expand('<sfile>:p:h') . '/lib.vim')

let s:root = tempname()
let s:plain = s:root . '/plain'
let s:proj = s:root . '/proj'
call mkdir(s:plain, 'p')
call mkdir(s:proj . '/rtl', 'p')
call writefile(cavim#toml#text(s:proj), s:proj . '/lazyverilog.toml')

call TEqual(cavim#toml#module_indent(s:plain . '/a.sv'), 1, 'no lazyverilog.toml: one level')
call TEqual(cavim#toml#module_indent(s:proj . '/rtl/a.sv'), 0, 'recommended toml: column 0')

let s:typed = "imodule m;\<CR>logic a;\<CR>always_comb begin\<CR>a = 1;\<CR>end\<CR>endmodule\<Esc>"
function! s:type(path) abort
  call writefile([], a:path)
  execute 'edit!' fnameescape(a:path)
  setlocal expandtab shiftwidth=4
  silent %delete _
  call feedkeys(s:typed, 'xt')
  return getline(1, '$')
endfunction

" ---- no project config: one level -------------------------------------------------
for s:ext in ['sv', 'v']
  call TEqual(s:type(s:plain . '/typed.' . s:ext), ['module m;', '    logic a;', '    always_comb begin',
        \ '        a = 1;', '    end', 'endmodule'], s:ext . ', no toml: typed body one level in')
  call TEqual(b:systemverilog_indent_modules, 1, s:ext . ', no toml: b:systemverilog_indent_modules = 1')
  bwipeout!
endfor

" ---- recommended config: column 0 everywhere ------------------------------------
for s:ext in ['sv', 'v']
  call TEqual(s:type(s:proj . '/rtl/typed.' . s:ext), ['module m;', 'logic a;', 'always_comb begin',
        \ '    a = 1;', 'end', 'endmodule'], s:ext . ', recommended toml: typed body in column 0')
  bwipeout!
endfor

" A file :Format leaves alone (the template expansion, formatter-stable with
" this toml): flattened and re-indented with gg=G it comes back unchanged.
let s:want = readfile(TTestdata('templates_expected_c1') . '/chip_top.sv')
let s:file = s:proj . '/rtl/chip_top.sv'
call writefile(map(copy(s:want), 'trim(v:val, " ", 1)'), s:file)
execute 'edit' fnameescape(s:file)
setlocal expandtab shiftwidth=4
normal! gg=G
call TEqual(getline(1, '$'), s:want, 'gg=G on a flattened :Format-stable file gives the :Format layout')

" = on a selection of body lines pushed one level in.
let s:body = search('^parameter DLY ', 'n')
call TTrue(s:body > 0, 'template body has the DLY parameter')
call setline(s:body, '    ' . getline(s:body))
execute s:body . 'normal! V='
call TEqual(getline(s:body), s:want[s:body - 1], '= on a selection: body line back to column 0')

" :Format (the server, same toml) agrees with the typed layout.
call TTrue(TWaitForServer(), 'server ready')
sleep 300m
call cavim#format('full', 1, line('$'))
call TEqual(getline(1, '$'), s:want, ':Format leaves the gg=G result as it is')
silent write
bwipeout!

" ---- the user's own setting wins; saving the toml updates open buffers -----------
let s:file = s:proj . '/rtl/own.sv'
call writefile(['module own;', 'endmodule'], s:file)
augroup test_indent_own
  autocmd!
  " Before the filetype is set, as a user's vimrc or ftplugin would.
  autocmd BufReadPre own.sv let b:systemverilog_indent_modules = 1
augroup END
execute 'edit' fnameescape(s:file)
call TEqual(b:systemverilog_indent_modules, 1, 'a value set before the indent file loads is kept')
call TFalse(get(b:, 'cavim_indent_auto', 0), 'and not marked automatic')
autocmd! test_indent_own
augroup! test_indent_own

let s:file2 = s:proj . '/rtl/follow.sv'
call writefile(['module follow;', 'endmodule'], s:file2)
execute 'edit' fnameescape(s:file2)
call TEqual(b:systemverilog_indent_modules, 0, 'follow.sv: column 0 from the toml')
execute 'split' fnameescape(s:proj . '/lazyverilog.toml')
silent %substitute/^default_indent_level_inside_outmost_block = 0/default_indent_level_inside_outmost_block = 1/
silent write
close
call TEqual(getbufvar(bufnr(s:file2), 'systemverilog_indent_modules'), 1, 'toml saved with 1: open buffer follows')
call TEqual(getbufvar(bufnr(s:file), 'systemverilog_indent_modules'), 1, 'user-set buffer untouched')

call TDone('test_indent_project')

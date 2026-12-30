" The settings file of a project is cavim.toml; lazyverilog.toml, its name until
" 2026-12, is still read where there is no cavim.toml, and :CvProjectNew renames it.
execute 'source' fnameescape(expand('<sfile>:p:h') . '/lib.vim')
set nomore hidden columns=160
let s:dir = resolve(TCopyFixture('rtltree'))
let s:new = s:dir . '/cavim.toml'
let s:old = s:dir . '/lazyverilog.toml'
call rename(s:new, s:old)
let s:good = readfile(s:old)
let s:bad = s:good + ['', '[lint.statement]', 'regisfalse = true']

function! s:info() abort
  CvInfo
  let l:text = join(getline(1, '$'), "\n")
  close
  return l:text
endfunction
function! s:marks(toml, n) abort
  let l:marks = []
  for l:i in range(200)
    let l:marks = map(copy(lsp#diag#GetDiagsForBuf(bufnr(a:toml))), '[v:val.range.start.line + 1, v:val.message]')
    if len(l:marks) == a:n
      break
    endif
    sleep 50m
  endfor
  return l:marks
endfunction
function! s:save(lines) abort
  call deletebufline('%', 1, '$')
  call setline(1, a:lines)
  write
endfunction
function! s:server_root() abort
  let l:res = cavim#lsp#execute('lazyverilog.projectInfo', [cavim#lsp#buffer_uri(), ''])
  return l:res.ok && type(l:res.result) == v:t_dict ? filter(copy(l:res.result), 'v:key =~# "^\\%(root\\|warning\\|files\\|filelists\\)$"') : {}
endfunction

" The old name alone.
execute 'edit' fnameescape(s:dir . '/m_top.sv')
call TTrue(TWaitForServer(), 'server ready')
call TEqual(cavim#eda#find_toml(s:dir . '/m_top.sv'), s:old, 'the old name is read')
call TEqual(cavim#eda#toml_name(), 'lazyverilog.toml', 'and messages name it')
let s:project = s:server_root()
call TEqual(get(s:project, 'root', ''), s:dir, 'the server has the project')
let s:text = s:info()
call TMatch(s:text, 'project    : [^\n]*/lazyverilog\.toml', 'CvInfo names it')
call TMatch(s:text, 'the old name; :cvprojectnew renames it to cavim\.toml', 'and says what to do')
execute 'edit' fnameescape(s:old)
call s:save(s:bad)
call TEqual(s:marks(s:old, 1), [[len(s:bad), '[lint.statement].regisfalse: unknown key, ignored']], 'saved: checked, on its line')

" Rename: not with unsaved changes, not without a yes.
call setline(1, '# not saved')
call cavim#config_set({'test_confirms': [1]})
messages clear
CvProjectNew
call TMatch(execute('messages'), 'not renamed, .*lazyverilog\.toml has changes that are not saved', 'unsaved changes: said')
call TEqual([filereadable(s:old), filereadable(s:new)], [1, 0], 'nothing renamed')
call s:save(s:good)
call TEqual(s:marks(s:old, 0), [], 'corrected')
execute 'edit' fnameescape(s:dir . '/m_top.sv')
call cavim#config_set({'test_confirms': [0]})
CvProjectNew
call TMatch(g:cavim_last_confirm, '^Rename .*/lazyverilog\.toml to cavim\.toml?', 'asked')
call TEqual([filereadable(s:old), filereadable(s:new)], [1, 0], 'no: nothing renamed')

" Yes, with the file open in another window; also when the directory is given.
execute 'split' fnameescape(s:old)
wincmd p
let s:oldbuf = bufnr(s:old)
call cavim#config_set({'test_confirms': [1]})
messages clear
execute 'CvProjectNew' fnameescape(s:dir)
call TEqual([filereadable(s:old), readfile(s:new)], [0, s:good], 'renamed, the text is the same')
call TMatch(execute('messages'), 'renamed to .*/cavim\.toml', 'said')
call TEqual([bufexists(s:oldbuf), bufwinnr(bufnr(s:new)) > 0, expand('%:t')], [0, 1, 'm_top.sv'], 'its window shows the new file')
call TEqual(cavim#eda#find_toml(expand('%:p')), s:new, 'and it is used')
call TEqual(s:server_root(), s:project, 'the server sees the same project')
call TFalse(s:info() =~# 'old name\|not read', 'CvInfo has nothing to say')
execute bufwinnr(bufnr(s:new)) . 'wincmd w'
call s:save(s:bad)
call TEqual(len(s:marks(s:new, 1)), 1, 'saved: checked')
call s:save(s:good)
call TEqual(s:marks(s:new, 0), [], 'corrected again')
only

" Both: only cavim.toml counts.
call writefile(['[design]', 'vcode = "nothing.f"'], s:old)
execute 'edit' fnameescape(s:dir . '/m_top.sv')
call TEqual(cavim#eda#find_toml(expand('%:p')), s:new, 'both: the new one')
call cavim#rescan()
call TEqual(s:server_root(), s:project, 'for the server too')
call TMatch(s:info(), 'the lazyverilog\.toml beside it is not read', 'CvInfo says so')
messages clear
CvProjectNew
call TMatch(execute('messages'), 'already uses .*/cavim\.toml; nothing written', 'nothing to rename')
call TTrue(filereadable(s:old), 'the other one stays')

" A nearer file with the old name is the project's, not one further up.
call mkdir(s:dir . '/sub')
call writefile(['[design]', 'vcode = "x.f"'], s:dir . '/sub/lazyverilog.toml')
call TEqual(cavim#eda#find_toml(s:dir . '/sub/a.sv'), s:dir . '/sub/lazyverilog.toml', 'the nearest')
call TDone('test_toml_names')

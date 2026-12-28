" A lint baseline belongs to the settings of the project, not to the text of
" its files: comments and layout of lazyverilog.toml leave it, and after a
" change of the filelist the last one is compared with, and said to be older.
execute 'source' fnameescape(expand('<sfile>:p:h') . '/lib.vim')
set nomore columns=200
let s:dir = TCopyFixture('lint_all')
let s:toml = s:dir . '/lazyverilog.toml'
let s:text = readfile(s:toml)
let s:list = readfile(s:dir . '/design.f')
call cavim#config_set({'lint_baseline_dir': s:dir . '/.baseline'})
execute 'edit' fnameescape(s:dir . '/m_top.sv')
call TTrue(TWaitForServer(), 'server ready')

function! s:new(toml, list) abort
  call writefile(a:toml, s:toml)
  call writefile(a:list, s:dir . '/design.f')
  CvRescan
  messages clear
  LintNew
  return matchstr(execute('messages'), 'LintNew: \zs[^\n]*')
endfunction
function! s:saved() abort
  return glob(s:dir . '/.baseline/*.json', 0, 1)
endfunction

LintBaseline
let s:first = s:saved()[0]
let s:same = '0 shown, 2 current. new=0 existing=2 resolved=0'
call TEqual(s:new(s:text, s:list), s:same, 'nothing changed')

" ---- what changes nothing ---------------------------------------------------------
let s:other = ['# a note', ''] + map(copy(s:text), 'substitute(v:val, "^enable = true$", "enable=true   # on", "")')
      \ + ['', '[format]', 'indent_size = 2', '[profile.syn]', 'vcode = "syn.f"', 'top = "m_sub"']
call TEqual(s:new(s:other, s:list), s:same, 'comments, blanks, other sections and other profiles')
call TEqual(s:new(s:text, ['// the design', ''] + s:list), s:same, 'a comment in the filelist')

" ---- a file more, a file less -----------------------------------------------------------
call writefile(['module m_more (', '    input wrong_name', ');', 'endmodule'], s:dir . '/m_more.sv')
call TEqual(s:new(s:text, s:list + ['./m_more.sv']),
      \ '1 shown, 3 current. new=1 existing=2 resolved=0 (baseline of an older filelist) naming=1', 'findings of an added file are new')
call TMatch(getqflist()[0].text, 'new/naming.*wrong_name', 'and listed')
call TEqual(s:new(s:text, s:list[:0]), '1 shown, 2 current. new=1 existing=1 resolved=1 (baseline of an older filelist) functional=1', 'a file less: its module is unknown')
call TEqual(len(s:saved()), 1, 'one baseline')
let s:inline = map(copy(s:text), 'v:val =~# "^vcode" ? "vcode = [\"m_top.sv\", \"m_sub.sv\"]" : v:val')
call TMatch(s:new(s:inline, s:list), 'no baseline', 'another kind of filelist')
call cavim#config_set({'test_confirms': [1]})
LintBaseline
call TEqual(s:new(map(copy(s:inline), 'substitute(v:val, "m_sub.sv\"", "&, \"m_more.sv\"", "")'), s:list),
      \ '1 shown, 3 current. new=1 existing=2 resolved=0 (baseline of an older filelist) naming=1', 'a file more in the toml itself')

" ---- what changes the findings ----------------------------------------------------------------
for [s:what, s:lines] in [['a macro', insert(copy(s:text), 'define = ["X"]', 1)], ['the top', insert(copy(s:text), 'top = "m_top"', 1)],
      \ ['a rule', s:text + ['[lint.style]', 'trailing_whitespace = true']], ['a pattern', map(copy(s:text), 'substitute(v:val, "\\^o_", "^out_", "")')],
      \ ['a rule off', map(copy(s:text), 'substitute(v:val, "^enable = true", "enable = false", "")')]]
  call TMatch(s:new(s:lines, s:list), '^no baseline for this project/configuration', s:what)
endfor

" ---- a baseline of an older Cavim, named by the text of both files ----------------------------------
call TEqual(s:new(s:text, s:list), s:same, 'back')
let s:json = json_decode(readfile(s:first)[0])
let s:old = sha256(json_encode([s:dir, readfile(s:toml, 'b'), readfile(s:dir . '/design.f', 'b')]))
call remove(s:json, 'filelist')
call mkdir(s:dir . '/.older')
call writefile([json_encode(extend(s:json, {'key': s:old}))], s:dir . '/.older/' . s:old . '.json')
call cavim#config_set({'lint_baseline_dir': s:dir . '/.older'})
call TEqual(s:new(s:text, s:list), s:same, 'is taken over')
call TMatch(s:new(s:text, s:list + ['./m_more.sv']), 'new=1 existing=2 resolved=0 (baseline of an older filelist)', 'with the filelist it was for')
call TDone('test_lint_baseline')

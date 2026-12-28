" Files in GBK: the server reads those that are not open as Vim would, and
" whatever compares a file with its buffer converts it first.
" test_gbk_control.vim runs the same steps on the project in UTF-8.
execute 'source' fnameescape(expand('<sfile>:p:h') . '/lib.vim')
set nomore columns=160
" The order of the bundle's system vimrc; the server is told when it starts.
set encoding=utf-8 fileencodings=ucs-bom,utf-8,gb18030,latin1
let s:enc = get(g:, 'cv_enc', 'gb18030')

function! s:wait(cond) abort
  for l:i in range(200)
    if eval(a:cond)
      return 1
    endif
    sleep 50m
  endfor
  return 0
endfunction
" The files of the project on disk, as UTF-8.
function! s:disk() abort
  let l:out = {}
  for l:f in glob('rtl/*', 1, 1)
    let l:out[l:f] = map(readfile(l:f), 'iconv(v:val, s:enc, "utf-8")')
  endfor
  return l:out
endfunction
" The lines of a file that are not in the original.
function! s:changed(file) abort
  return filter(s:disk()[a:file], 'index(s:orig[a:file], v:val) < 0')
endfunction
function! s:messages() abort
  return substitute(execute('messages'), '\n', ' ', 'g')
endfunction
" Only leaf.sv is open.
function! s:start() abort
  silent wall
  for l:f in ['mid.sv', 'top.sv', 'sink.sv', 'ports.svh']
    execute 'silent! bwipeout! rtl/' . l:f
  endfor
  edit rtl/leaf.sv
  only
  call cavim#lsp#wait_parsed(bufnr('%'))
  let s:uri = cavim#lsp#buffer_uri()
  messages clear
  return s:wait('len(get(cavim#lsp#execute("lazyverilog.rtlTreeReverse", [s:uri]).result, "children", [])) == 2')
endfunction

let s:dir = resolve(TCopyFixture('paths'))
for s:f in glob(s:dir . '/rtl/*', 1, 1)
  call writefile(map(readfile(s:f), 'iconv(v:val, "utf-8", s:enc)'), s:f)
endfor
execute 'cd' fnameescape(s:dir)
let s:orig = s:disk()
edit rtl/leaf.sv
call TTrue(TWaitForServer(), 'server ready')
call TEqual(&fileencoding, s:enc, 'fixture encoding')

" ---- Connect with a route through files that are not open, then undo ------------
call TTrue(s:start(), 'project indexed')
call cavim#config_set({'test_confirms': repeat([1], 8), 'test_selects': [], 'test_inputs': []})
Connect top.u_mid.u_leaf.o_busy top.u_sink.i_hold
call TEqual(s:changed('rtl/sink.sv'), [], 'nothing in the sink')
call TMatch(join(s:changed('rtl/top.sv'), "\n"), '\.i_hold(\h\w*)  // 未用', 'Connect applied: ' . s:messages())
call TMatch(join(s:changed('rtl/mid.sv'), "\n"), '\.o_busy\s*(', 'and in the level between')
call cavim#config_set({'test_confirms': [1]})
ConnectUndo
call TEqual(s:disk(), s:orig, 'ConnectUndo restores the saved files')

" ---- CvUpdate of parents that are not open ---------------------------------------
call TTrue(s:start(), 'project indexed')
call setline(5, '    input  logic       i_new,')
call append(5, '    input  logic [7:0] i_d,')
silent write
call cavim#lsp#wait_parsed(bufnr('%'))
call cavim#config_set({'test_selects': [1, 0], 'test_confirms': [1, 1]})
CvUpdate leaf
call TMatch(join(s:changed('rtl/mid.sv'), "\n"), '\.i_new\s*()', 'CvUpdate applies: ' . s:messages())
call cavim#config_set({'test_confirms': [1]})
ConnectUndo
call TEqual(s:disk()['rtl/mid.sv'], s:orig['rtl/mid.sv'], 'its undo restores the parent')
call setline(1, s:orig['rtl/leaf.sv'])
silent execute (len(s:orig['rtl/leaf.sv']) + 1) . ',$delete _'
silent write
call TEqual(s:disk(), s:orig, 'as at the start')

" ---- a quick fix behind Chinese text ----------------------------------------------
edit rtl/top.sv
call search('低位')
call TTrue(s:wait('match(map(lsp#diag#GetDiagsForBuf(), "v:val.range.start.line"), "^" . (line(".") - 1) . "$") >= 0'), 'width diagnostic')
let g:cavim.test_selects = []
CvAction
call TTrue(match(g:cavim_last_select, 'Cast to 4 bits') >= 0, 'quick fix offered: ' . string(g:cavim_last_select))

" ---- references and rename in files that are not open -------------------------------
call TTrue(s:start(), 'project indexed')
call cursor(4, 28)
silent LspShowReferences
call s:wait('len(getloclist(0)) > 0')
let s:refs = []
for s:q in getloclist(0)
  call bufload(s:q.bufnr)
  call add(s:refs, strpart(getbufline(s:q.bufnr, s:q.lnum)[0], s:q.col - 1, 5))
endfor
call TTrue(len(s:refs) >= 4 && uniq(copy(s:refs)) ==# ['rst_n'], 'references are on the name: ' . string(s:refs))
silent! lclose
call TTrue(s:start(), 'project indexed')
call cursor(4, 28)
LspRename rst_x
call s:wait('match(getbufline("rtl/ports.svh", 1, "$"), "rst_x") >= 0 && match(getbufline("rtl/mid.sv", 1, "$"), "rst_x") >= 0')
silent wall
call TEqual(s:changed('rtl/mid.sv'), ['        /* 复位 */ .rst_x (rst_n),'], 'renamed after a Chinese comment')
call TEqual(s:changed('rtl/ports.svh'), ['/* 端口 */ .clk(clk), /* 复位 */ .rst_x(rst_n),'], 'renamed in the header')
call TEqual(s:changed('rtl/top.sv'), [], 'and nowhere else')

" ---- a group exported through a file that is not open ---------------------------------
silent! %bwipeout!
let s:dir = resolve(TCopyFixture('paths_group'))
call writefile(map(readfile(s:dir . '/isp.sv'), 'iconv(v:val, "utf-8", s:enc)'), s:dir . '/isp.sv')
let s:saved = readfile(s:dir . '/isp.sv')
execute 'cd' fnameescape(s:dir)
edit chip.sv
call cavim#lsp#wait_parsed(bufnr('%'))
let s:uri = cavim#lsp#buffer_uri()
call TTrue(s:wait('type(cavim#lsp#execute("lazyverilog.rtlTree", [s:uri]).result) == v:t_dict && cavim#lsp#execute("lazyverilog.rtlTree", [s:uri]).result->string() =~# "U_SRC"'), 'project indexed')
messages clear
call cavim#config_set({'test_selects': [], 'test_confirms': [1]})
ExportGroup U_ISP.U_SRC.out isp
let s:text = getbufline('isp.sv', 1, '$')
call TMatch(join(s:text, "\n"), 'output wire \[11:0\] isp_data', 'ExportGroup applied: ' . s:messages())
call TEqual(s:text[0], '// 图像处理', 'comments kept')
call cavim#config_set({'test_confirms': [1]})
ConnectUndo
call TEqual(getbufline('isp.sv', 1, '$'), map(copy(s:saved), 'iconv(v:val, s:enc, "utf-8")'), 'ConnectUndo before saving')
silent wall
call TEqual(readfile('isp.sv'), s:saved, 'and the file can be written again')

" ---- the lines of a file as its buffer has them -----------------------------------------
let s:file = tempname()
for [s:lines, s:flags] in [
      \ [["// 复位\r", "x\r", ''], 'dos gb18030'], [["// 复位", 'x', ''], 'unix gb18030'], [["// 复位", 'x', ''], 'unix utf-8'],
      \ [["\xef\xbb\xbf// 复位", 'x', ''], 'unix utf-8'], [["caf\xe9", ''], 'unix latin1'], [['plain', ''], 'unix utf-8'], [[], 'unix '],
      \ [["a\r", 'b', ''], 'unix utf-8']]
  let [s:ff, s:enc] = split(s:flags, ' ', 1)
  call writefile(map(copy(s:lines), 's:enc ==# "gb18030" ? iconv(v:val, "utf-8", s:enc) : v:val'), s:file, 'b')
  let s:unloaded = cavim#lsp#file_lines(s:file)
  execute 'split' fnameescape(s:file)
  call TEqual(&fileformat, s:ff, s:flags . ': Vim agrees on the format')
  call TEqual(s:unloaded, getline(1, '$'), s:flags . ': not loaded')
  call TEqual(cavim#lsp#file_lines(s:file), getline(1, '$'), s:flags . ': loaded')
  bwipeout!
endfor
call TDone(expand('<sfile>:t:r'))

" A project whose path has Chinese characters, blanks and characters that a URI
" escapes works like any other.
execute 'source' fnameescape(expand('<sfile>:p:h') . '/lib.vim')
set nomore columns=160
let s:base = TCopyFixture('paths')

function! s:wait(cond) abort
  for l:i in range(200)
    if eval(a:cond)
      return 1
    endif
    sleep 50m
  endfor
  return 0
endfunction

" ---- one spelling, both ways -----------------------------------------------------
for s:p in ['/项目/a.sv', '/tmp/工程 甲/a+b(1)@v#2%d[x]~.sv', '/1/a.sv', "/tmp/\xc9\xe8.sv", '/tmp/plain-1_a.sv']
  let s:u = cavim#lsp#uri_from_fname(s:p)
  call TEqual(s:u, lsp#util#LspFileToUri(s:p), 'the spelling of the client: ' . s:p)
  call TEqual(cavim#lsp#fname_from_uri(s:u), s:p, 'and back: ' . s:p)
  call TEqual(lsp#util#LspUriToFile(s:u), s:p, 'and back by the client: ' . s:p)
endfor
call TEqual(cavim#lsp#uri_from_fname('/x/工.sv'), 'file:///x/%E5%B7%A5.sv', 'the bytes of UTF-8')

" ---- the commands ----------------------------------------------------------------
for s:name in ['项目 甲', 'a b+c(1)@v#2%d']
  silent! %bwipeout!
  let s:dir = s:base . '/' . s:name
  call mkdir(s:dir)
  call system('cp -r ' . join(map(['lazyverilog.toml', 'design.f', 'rtl'], 'shellescape(s:base . "/" . v:val)'), ' ')
        \ . ' ' . shellescape(s:dir))
  execute 'edit' fnameescape(s:dir . '/rtl/leaf.sv')
  call TTrue(TWaitForServer(), 'server ready')
  let s:uri = cavim#lsp#buffer_uri()
  call TTrue(s:wait('type(cavim#lsp#execute("lazyverilog.rtlTreeReverse", [s:uri]).result) == v:t_dict'
        \ . ' && len(cavim#lsp#execute("lazyverilog.rtlTreeReverse", [s:uri]).result.children) == 2'), s:name . ': project indexed')
  Lint
  call TTrue(len(getqflist()) > 0, s:name . ': Lint finds the port names')
  let s:syms = map(filter(cavim#lsp#rpc('workspace/symbol', {'query': 'leaf'}).result, 'v:val.name ==# "leaf"'),
        \ 'v:val.location.uri')
  call TEqual(filter(s:syms, 'stridx(cavim#lsp#fname_from_uri(v:val), s:dir . "/") == 0'), [s:uri], s:name . ': one symbol')

  " Another file second: its definition is in the index and open.
  execute 'edit' fnameescape(s:dir . '/rtl/top.sv')
  let s:text = getline(1, '$')
  call append(line('$') - 1, '            wire          crooked ;')
  Format
  call TEqual(getline(line('$') - 1), '  wire crooked;', s:name . ': Format works')
  silent %delete _
  call setline(1, s:text)
  call cavim#lsp#wait_parsed(bufnr('%'))
  let s:tree = cavim#lsp#execute('lazyverilog.rtlTree', [cavim#lsp#buffer_uri()]).result
  call TEqual(map(copy(s:tree.children), 'v:val.inst'), ['u_mid', 'u_leaf', 'u_sink'], s:name . ': each instance once')
  let s:elab = {}
  call TTrue(s:wait('type(extend(s:, {"elab": cavim#lsp#execute("lazyverilog.rtlTreeElab", [cavim#lsp#buffer_uri()])}).elab) == v:t_dict'
        \ . ' && type(s:elab.result) == v:t_dict && len(get(s:elab.result, "children", [])) == 3'), s:name . ': elaborated tree')
  write

  " The parents of the changed module are not open.
  execute 'edit' fnameescape(s:dir . '/rtl/leaf.sv')
  silent execute 'bwipeout!' fnameescape(s:dir . '/rtl/top.sv')
  call setline(6, '    input  logic       i_new,')
  call append(6, '    output logic [7:0] o_q,')
  write
  call cavim#lsp#wait_parsed(bufnr('%'))
  call s:wait('len(get(cavim#lsp#execute("lazyverilog.rtlTreeReverse", [s:uri]).result, "children", [])) == 2')
  messages clear
  call cavim#config_set({'test_selects': [1, 0], 'test_confirms': [1, 1]})
  CvUpdate leaf
  call TMatch(join(readfile(s:dir . '/rtl/mid.sv'), "\n"), '\.i_new\s*()', s:name . ': CvUpdate applies the first time '
        \ . substitute(execute('messages'), '\n', ' ', 'g'))
endfor
call TDone('test_special_paths')

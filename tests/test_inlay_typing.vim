" Inlay hints stay while one types, so that the text does not move sideways, and are
" those of the new text after <Esc>.
execute 'source' fnameescape(expand('<sfile>:p:h') . '/lib.vim')

let s:dir = TCopyFixture('interface')

function! s:drive(name, lines, steps) abort
  let l:file = s:dir . '/' . a:name
  if !empty(a:lines)
    call writefile(a:lines, l:file)
  endif
  let l:plan = {'file': l:file, 'steps': a:steps, 'out': l:file . '.out'}
  call writefile([json_encode(l:plan)], l:file . '.plan')
  let $CV_DRIVE_PLAN = l:file . '.plan'
  " (See test_extras_snippet: a FIFO for script(1), sh for the command.)
  let l:saved = [&shell, &shellcmdflag, &shellredir, &shellquote, &shellxquote]
  set shell=/bin/sh shellcmdflag=-c shellredir=>%s\ 2>&1 shellquote= shellxquote=
  try
    let l:fifo = tempname()
    call system('mkfifo ' . shellescape(l:fifo))
    call system(printf('TERM=xterm timeout 70 script -qec %s /dev/null <>%s >/dev/null 2>&1',
          \ shellescape(printf('%s -Nu %s -i NONE -S %s', v:progpath,
          \ g:cv_root . '/tests/minimal.vim', g:cv_root . '/tests/drive_typing.vim')), shellescape(l:fifo)))
  finally
    let [&shell, &shellcmdflag, &shellredir, &shellquote, &shellxquote] = l:saved
  endtry
  return filereadable(l:plan.out) ? json_decode(readfile(l:plan.out)[0]) : {'seen': ['no output'], 'text': []}
endfunction

let s:hint = 'join(map(filter(prop_list(search("^ *m_dst u_dst", "nw"), {"types": ["LspInlayHintsType", "LspInlayHintsParam"]}), "has_key(v:val, \"text\")"), "v:val.text"))'
" The server says during the typing that there are new hints; or hints asked for right
" before it arrive.
let s:answered = '!empty(cavim#lsp#rpc("textDocument/documentSymbol", {"textDocument": {"uri": cavim#lsp#buffer_uri()}}))'
let s:r = s:drive('m_top.sv', [], [
      \ [s:hint . ' =~# "3/3 ports"', "/\\.i_data (s_data)\<CR>ddO// typed"],
      \ ['mode() ==# "i" && getline(".") =~# "typed$" && ' . s:answered, '=cavim#inlay#on_refresh({"fn": {"sendResponse": {-> 0}}}, {})'],
      \ ['', '=execute("call lsp#inlayhints#LspInlayHintsUpdateNow(bufnr(\"%\"))")'],
      \ ['get(b:, "cavim_inlay_timer", -1) == -1 && empty(timer_info(get(b:, "LspInlayHintsTimer", -1))) && ' . s:answered, '=' . s:hint],
      \ ['', "\<Esc>"],
      \ ['mode() ==# "n" && ' . s:hint . ' =~# "2/3 ports"', '=' . s:hint]])
call TMatch(get(s:r.seen, 2, ''), '3/3 ports', 'the hints stay while one types')
call TMatch(get(s:r.seen, 3, ''), '2/3 ports', 'and are new after <Esc>')
call TDone('test_inlay_typing')

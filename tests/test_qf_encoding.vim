" The preview's "matches run input" for files that are not plain UTF-8: the
" hash is of the bytes in the file, not of the text in the buffer.
execute 'source' fnameescape(expand('<sfile>:p:h') . '/lib.vim')
set nomore hidden fileencodings=ucs-bom,utf-8,gb18030
let s:dir = resolve(TCopyFixture('qf_encoding'))
" (Not a fixture: Git may turn its line ends into LF.)
call writefile(map(readfile(s:dir . '/gbk.sv'), 'v:val . "\r"'), s:dir . '/dos.sv')
let s:names = ['gbk', 'bom', 'utf8', 'dos', 'utf16']
let s:fake = s:dir . '/fake-vcs.sh'
call writefile(['#!/bin/sh', 'prev=""', 'for a in "$@"; do [ "$prev" = "-l" ] && log="$a"; prev="$a"; done',
      \ 'for f in ' . join(s:names) . '; do printf "Error-[X] Text\n$f.sv, 3\n\n"; done > "$log"', 'exit 1'], s:fake)
call setfperm(s:fake, 'rwxr-xr-x')
call cavim#config_set({'eda': {'vcs': s:fake}})
for s:name in s:names
  execute 'edit' s:dir . '/' . s:name . '.sv'
endfor
call TEqual(map(copy(s:names), 'getbufvar(v:val . ".sv", "&fileencoding") . getbufvar(v:val . ".sv", "&bomb") . getbufvar(v:val . ".sv", "&fileformat")'),
      \ ['gb180300unix', 'utf-81unix', 'utf-80unix', 'gb180300dos', 'utf-16le1unix'], 'setup: read as they are')
Vcs
call TEqual(cavim#eda#wait('VCS', 20000), 1, 'compiler finished')
function! s:label(n) abort
  copen
  call cursor(a:n, 1)
  normal p
  let l:id = filter(popup_list(), 'popup_getoptions(v:val).title =~# " / "')[0]
  let l:text = matchstr(getbufline(winbufnr(l:id), 1)[0], '\[\zs[^]]*')
  normal p
  return l:text
endfunction
call TEqual(map(range(1, 5), 's:label(v:val)'), repeat(['buffer / matches run input'], 5), 'untouched files match')
for s:name in s:names
  call setbufline(s:name . '.sv', 3, '  logic changed;')
endfor
call TEqual(map(range(1, 5), 's:label(v:val)'), repeat(['unsaved buffer / differs from run input'], 5), 'edited ones differ')
" Changed on disk behind the buffer's back: the buffer still is what ran.
for s:name in s:names[: 3]
  call setbufline(s:name . '.sv', 3, '  logic unused;')
  call writefile(['// other'], s:dir . '/' . s:name . '.sv')
endfor
call TEqual(map(range(1, 4), 's:label(v:val)'), repeat(['unsaved buffer / matches run input'], 4), 'changed back: the text that ran')
call TDone('test_qf_encoding')

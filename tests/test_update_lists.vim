" :CvUpdate and the commas of a list with a translate_off region or an `ifdef: the
" list is right with and without the region and in each branch, else the instance is
" left out and named, and the others are updated.
execute 'source' fnameescape(expand('<sfile>:p:h') . '/lib.vim')
set nomore hidden noswapfile
let s:dir = TCopyFixture('update_lists')
execute 'edit' fnameescape(s:dir . '/top.sv')
call TTrue(TWaitForServer(), 'server ready')
let s:left = readfile(s:dir . '/left.sv')
messages clear
call cavim#config_set({'test_confirms': [3, 1], 'test_selects': [1, 0]})
CvUpdate cnt
call TEqual(getline(1, '$'), readfile(s:dir . '/top.expected'), 'the lists after the update')

let s:preview = join(g:cavim_last_confirm_preview, "\n")
for s:line in ['cannot remove a binding behind a translate_off region at left.u_first', 'cannot remove a binding behind a translate_off region at left.u_last',
      \ 'cannot remove a parameter next to a translate_off region at left.u_param',
      \ 'conditional first connection at left.u_branch: no place for a new one that is right with and without its `ifdef']
  call TTrue(stridx(s:preview, "\n! not updated: " . s:line . "\n") > 0, 'preview: ' . s:line)
endfor
call TMatch(execute('messages'), 'CvUpdate cnt: 10 instance(s) updated\..* 4 instance(s) not updated: conditional first connection at left\.u_branch: .* and 3 more', 'last message')
call TEqual(readfile(s:dir . '/left.sv'), s:left, 'the instances left out are as they were')
call TFalse(bufloaded(s:dir . '/left.sv'), 'and their file is not open')

" As the simulator and synthesis read it, in each branch.
if executable('iverilog')
  let s:text = join(getline(1, '$'), "\n")
  let s:synth = substitute(s:text, '// synopsys translate_off\_.\{-}translate_on', '', 'g')
  for [s:name, s:source] in [['simulation', s:text], ['synthesis', s:synth]]
    call writefile(split(s:source, "\n"), s:dir . '/read.v')
    for s:define in ['', '-DNETLIST ']
      call TEqual(systemlist('iverilog -g2012 -Wimplicit -t null ' . s:define . shellescape(s:dir . '/read.v')), [],
            \ s:name . ' ' . s:define . 'compiles, no implicit wire')
    endfor
  endfor
endif

" Only instances that are left out: the first reasons, nothing changed.
silent write
messages clear
call cavim#config_set({'test_confirms': [3, 1], 'test_selects': [1, 0]})
CvUpdate cnt
call TMatch(execute('messages'), 'CvUpdate: conditional first connection at left\.u_branch: .*; .*left\.u_first; .*left\.u_last and 1 more', 'all left out')
call TEqual(readfile(s:dir . '/left.sv'), s:left, 'all left out: nothing changed')
call TDone('test_update_lists')

" :CvNew: the file name taken as :edit takes it,
" names an identifier can have, the bundled templates when new files get none,
" an error for a template that is not there, and a buffer that :wa writes.
execute 'source' fnameescape(expand('<sfile>:p:h') . '/lib.vim')

let s:dir = tempname()
call mkdir(s:dir . '/a b', 'p')
call mkdir(s:dir . '/work', 'p')
execute 'cd' fnameescape(s:dir)
let $CV_WORK = s:dir . '/work'

function! s:leave() abort
  call feedkeys("\<Esc>", 'xt')
  call vsnip#deactivate()
endfunction
function! s:new(args) abort
  let l:r = cavim#extras#new_command(a:args)
  call s:leave()
  return l:r
endfunction

" ---- the file argument ----
for [s:arg, s:want] in [['$CV_WORK/env.sv', '/work/env.sv'], ['a\ b/x.sv', '/a b/x.sv'], ['a b/y.sv', '/a b/y.sv']]
  call TEqual(s:new('rtl ' . s:arg), 1, s:arg . ': made')
  call TEqual(expand('%:p'), s:dir . s:want, s:arg . ': the file of :edit')
  call TTrue(search('\C^module ', 'nw') > 0, s:arg . ': has a module')
endfor
execute 'edit' fnameescape(s:dir . '/work/here.sv')
call TEqual(s:new('rtl %:h/next.sv'), 1, '%:h: made')
call TEqual(expand('%:p'), s:dir . '/work/next.sv', '%:h: beside the current file')
silent %delete _
call TEqual(s:new('rtl $CV_WORK/next.sv'), 1, 'the current file, now empty, under another spelling')
call TTrue(search('\C^module NEXT\>', 'nw') > 0, 'filled in place')

" ---- modified: :wa writes it ----
call TEqual(s:new('rtl work/fifo.sv'), 1, 'fifo.sv made')
call TEqual(&modified, 1, 'an untouched :CvNew buffer counts as modified')
silent wall
call TTrue(filereadable(s:dir . '/work/fifo.sv'), ':wa writes the file')
call TMatch(join(readfile(s:dir . '/work/fifo.sv'), "\n"), 'module FIFO\>', 'with its text')
execute 'edit' fnameescape(s:dir . '/work/mistyped.sv')
call s:leave()
call TEqual(&modified, 0, ':edit of a new name: closes without a question')

" ---- names ----
for [s:f, s:want] in [['my-fifo.sv', ['MY_FIFO', 'MY_FIFO', 'TB_MY_FIFO']], ['2port.sv', ['M_2PORT', 'M_2PORT', 'TB_M_2PORT']],
      \ ['fifo.v2.sv', ['FIFO_V2', 'FIFO_V2', 'TB_FIFO_V2']], ['tb_2port.sv', ['TB_2PORT', 'M_2PORT', 'TB_M_2PORT']],
      \ ['a b.sv', ['A_B', 'A_B', 'TB_A_B']], ['core.sv', ['CORE', 'CORE', 'TB_CORE']]]
  let s:n = cavim#extras#file_names(s:f)
  call TEqual([s:n.module, s:n.dut, s:n.tb], s:want, s:f . ': names')
endfor
let s:files = []
for [s:kind, s:f] in [['rtl', 'my-fifo.sv'], ['tb', 'my-fifo-tb.sv'], ['rtl', '2port.sv'], ['tb', 'tb_2port.sv'], ['pkg', 'my-pkg.sv'], ['if', 'my-if.sv']]
  call TEqual(s:new(s:kind . ' work/' . s:f), 1, s:f . ': made')
  silent write
  call add(s:files, s:f)
endfor
if executable('iverilog')
  for s:f in ['my-fifo.sv', '2port.sv']
    let s:out = system('cd ' . shellescape(s:dir . '/work') . ' && iverilog -g2012 -tnull ' . s:f)
    call TEqual([v:shell_error, s:out], [0, ''], s:f . ': compiles')
  endfor
endif

" ---- templates ----
call cavim#config_set({'extras': {'new_file_template': 0}})
execute 'edit' fnameescape(s:dir . '/work/plain.sv')
call TEqual(getline(1, '$'), [''], 'new_file_template 0: a new file is empty')
call TEqual(s:new('rtl work/zero.sv'), 1, 'but :CvNew was asked for a template')
call TTrue(search('\C^module ZERO\>', 'nw') > 0, 'the bundled one')

for [s:name, s:pat] in [['named.sv', '^module NAMED\>'], ['named_pkg.sv', '^package \w'], ['tb_named.sv', '^module TB_NAMED\>']]
  call TEqual(s:new('work/' . s:name), 1, s:name . ' without the kind')
  call TTrue(search('\C' . s:pat, 'nw') > 0, 'the name tells it')
endfor

" a name without an extension is a SystemVerilog file; no argument at all
" gives the kinds, not Vim's E471
call TEqual(s:new('pkg work/crc_dma_pkg'), 1, 'a name without an extension')
call TEqual(expand('%:t'), 'crc_dma_pkg.sv', 'is a .sv file')
call TTrue(search('\C^package \w', 'nw') > 0, 'from the template')
messages clear
let s:thrown = ''
try
  CvNew
catch
  let s:thrown = v:exception
endtry
call TEqual(s:thrown, '', ':CvNew alone')
call TMatch(execute('messages'), 'Usage: :cvnew {rtl|top|tb|pkg|if} \[file\]', 'says how it is used')

let s:own = s:dir . '/own'
call mkdir(s:own)
call writefile(['// own template'], s:own . '/newfile.sv')
call cavim#config_set({'extras': {'new_file_template': s:own}})
call TEqual(s:new('rtl work/mine.sv'), 1, "the user's directory")
call TEqual(getline(1), '// own template', 'gives the text')
let s:buf = bufnr('%')
call TEqual(s:new('tb work/none.sv'), 0, 'no tb template in it')
call TMatch(execute('messages'), 'CvNew: cannot read the template \S*own/tb.sv', 'the error names the file')
call TEqual([bufnr('%'), bufexists(s:dir . '/work/none.sv')], [s:buf, 0], 'and nothing was opened')
call TDone('test_cvnew')

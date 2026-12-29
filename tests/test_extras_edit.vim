" Bundled extras as configured by autoload/cavim/extras.vim:
" easy-align Verilog delimiters, surround begin/end targets, signify sign
" priority / VCS list / size limit, fzf + rg file and grep pickers, and the
" mapping layout (no prefix clashes with Cavim's buffer mappings).
execute 'source' fnameescape(expand('<sfile>:p:h') . '/lib.vim')

" ---- easy-align ------------------------------------------------------------
let s:dir = TCopyFixture('extras')
" signify decides which VCS tools exist when it first loads (the first buffer
" opened), so the stand-in git (testdata/extras/vcs/git, used below) must be
" on PATH before any file is edited; machines without git rely on it.
let $PATH = s:dir . '/vcs:' . $PATH
execute 'edit' s:dir . '/align.sv'
call TEqual(&filetype, 'systemverilog', 'fixture is systemverilog')
call TEqual(maparg('ga', 'n'), '<Plug>(EasyAlign)', 'ga (normal) -> EasyAlign')
call TEqual(maparg('ga', 'x'), '<Plug>(EasyAlign)', 'ga (visual) -> EasyAlign')
" ga} from the first line of each paragraph, with the delimiter key.
for [s:lnum, s:keys] in [[6, '='], [10, '='], [10, '/'], [16, '('], [16, ')'], [16, '/'], [2, '/']]
  call feedkeys(s:lnum . 'Gga}' . s:keys, 'xt')
endfor
call TEqual(getline(1, '$'), readfile(s:dir . '/align.expected.sv'),
      \ 'ports, <= / =, // comments and .port (sig) connections aligned')
call feedkeys('u', 'xt')
call TEqual(getline(2), '  input wire clk, // clock', 'each alignment is one undo step')
bwipeout!

" ---- surround: begin/end -----------------------------------------------------
new
setfiletype systemverilog
setlocal shiftwidth=2 expandtab
call setline(1, ['always_comb', '  if (en)', '  q = d;'])
call TEqual(b:surround_101, "begin\n\r\nend", 'e target defined in verilog buffers')
call feedkeys('3GySSe', 'xt')
call TEqual(getline(1, '$'), ['always_comb', '  if (en)', '  begin', '    q = d;', '  end'],
      \ 'ySSe wraps the line in begin/end')
call setline(1, ['x = 1;', 'y = 2;'])
3,$delete _
call feedkeys('1GVjSe', 'xt')
call TEqual(getline(1, 4), ['begin', '  x = 1;', '  y = 2;', 'end'], 'V..Se wraps a selection')
call feedkeys('u', 'xt')
call feedkeys('1Gysiw)', 'xt')
call TEqual(getline(1), '(x) = 1;', 'plain ysiw) still works')
call feedkeys('2G.', 'xt')
call TEqual(getline(2), '(y) = 2;', 'repeat with . (vim-repeat)')
bwipeout!
new
setfiletype text
call TFalse(exists('b:surround_101'), 'no begin/end target outside Verilog')
bwipeout!

" ---- signify -------------------------------------------------------------------
" A stand-in git (testdata/extras/vcs/git) gives a fixed diff for any file,
" so this runs the same on machines without git or svn.
call TEqual(g:signify_priority, 5, 'signify signs below LSP diagnostics (10 - severity)')
call TEqual(g:signify_skip.vcs.allow, ['git', 'svn', 'hg', 'perforce'], 'probed VCS list')
" signify asks git only about a file below a .git.
call mkdir(s:dir . '/vcs/.git')
let v:errmsg = ''
execute 'edit' s:dir . '/vcs/m.sv'
let s:signs = []
for s:i in range(50)
  let s:signs = sign_getplaced(bufnr('%'), {'group': '*'})[0].signs
  if len(filter(copy(s:signs), 'v:val.name =~# "^Signify"')) >= 2
    break
  endif
  sleep 100m
endfor
call filter(s:signs, 'v:val.name =~# "^Signify"')
call TEqual(map(copy(s:signs), '[v:val.lnum, v:val.name, v:val.priority]'),
      \ [[2, 'SignifyChange', 5], [4, 'SignifyAdd', 5]], 'signs from the diff, at priority 5')
call TEqual(v:errmsg, '', 'no E475 from job_stop (patches/vim-signify/0001)')
call feedkeys('1G]c', 'xt')
call TEqual(line('.'), 2, ']c jumps to the next hunk')
" Files over extras.signify_max_bytes are skipped.
call cavim#config_set({'extras': {'signify_max_bytes': 40}})
call writefile(readfile(s:dir . '/vcs/m.sv'), s:dir . '/vcs/big.sv')
execute 'edit' s:dir . '/vcs/big.sv'
sleep 1
call TEqual(filter(sign_getplaced(bufnr('%'), {'group': '*'})[0].signs, 'v:val.name =~# "^Signify"'),
      \ [], 'file over the size limit gets no signify signs')
call TTrue(has_key(g:signify_skip_filename, resolve(s:dir . '/vcs/big.sv')), 'recorded in signify_skip_filename')
call cavim#config_set({'extras': {'signify_max_bytes': 2000000}})

" ---- fzf + rg ------------------------------------------------------------------
call TEqual($FZF_DEFAULT_COMMAND, 'rg --files', ':Files lists with rg')
call TEqual($RIPGREP_CONFIG_PATH, g:cv_root . '/etc/ripgreprc', 'bundled ripgreprc')
call TMatch($FZF_DEFAULT_OPTS, '--with-shell="bash -c"', 'fzf child commands use bash, not $SHELL')
execute 'cd' fnameescape(s:dir . '/fzfproj')
" --select-1 accepts the only match without a keypress.  Candidates the
" excludes must drop: .svn/ (hidden), csrc/ and *.daidir/ (ripgreprc).
let s:opts = $FZF_DEFAULT_OPTS
let $FZF_DEFAULT_OPTS .= ' --query=alu --select-1'
function! s:wait_buf(pat) abort
  for l:i in range(100)
    if bufname('%') =~# a:pat
      return 1
    endif
    sleep 100m
  endfor
  return 0
endfunction
Files
call TTrue(s:wait_buf('rtl/alu\.sv$'), ':Files opens the only source match (got ' . bufname('%') . ')')
enew
Rg module alu
call TTrue(s:wait_buf('rtl/alu\.sv$'), ':Rg finds only the source file (got ' . bufname('%') . ')')
let $FZF_DEFAULT_OPTS = s:opts
cd -

" ---- mapping layout ------------------------------------------------------------
call TEqual(maparg('<C-p>', 'n'), ':Files<CR>', '<C-p> -> :Files')
call TEqual(maparg('<Leader>b', 'n'), ':Buffers<CR>', '<Leader>b -> :Buffers')
call TEqual(maparg('<Leader>g', 'n'), ':RG<CR>', '<Leader>g -> :RG')
call TEqual(maparg('<Leader>G', 'n'), ':Rg <C-R><C-W><CR>', '<Leader>G -> :Rg word')
" No mapping may be a strict prefix of a Cavim buffer mapping or the
" other way round: Vim would wait 'timeoutlen' on the shorter one.
execute 'edit' s:dir . '/align.sv'
let s:ours = filter(maplist(), 'v:val.buffer && v:val.mode =~# "[nx ]"')
call TTrue(len(s:ours) >= 9, 'Cavim buffer mappings present')
let s:clash = []
for s:o in s:ours
  for s:m in filter(maplist(), '!v:val.buffer && v:val.mode =~# "[nvx ]"')
    let [s:a, s:b] = [s:o.lhsraw, s:m.lhsraw]
    if s:a !=# s:b && (stridx(s:a, s:b) == 0 || stridx(s:b, s:a) == 0)
      call add(s:clash, s:o.lhs . ' vs ' . s:m.lhs)
    endif
  endfor
endfor
call TEqual(s:clash, [], 'no prefix clashes with Cavim mappings')

call TDone('test_extras_edit')

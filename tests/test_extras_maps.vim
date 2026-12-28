" The extras' default mappings follow
" extras.mappings and never replace a user's mapping; a plugin whose library
" did not load is skipped with the reason and leaves no settings behind;
" signify's size exclusions are kept apart from the user's own.
execute 'source' fnameescape(expand('<sfile>:p:h') . '/lib.vim')

" Run a separate Vim: cmd before the plugin loads, then write the value of
" each expression in exprs.
function! s:probe(cmd, exprs, ...) abort
  let l:out = tempname()
  let l:env = 'env -u FZF_DEFAULT_COMMAND -u FZF_DEFAULT_OPTS -u RIPGREP_CONFIG_PATH '
  call system(printf('%s%s -Nu %s -i NONE -es --cmd %s %s -c %s -c "qa!" </dev/null', l:env,
        \ shellescape(v:progpath), shellescape(g:cv_root . '/tests/minimal.vim'),
        \ shellescape(a:cmd), a:0 ? '--cmd ' . shellescape(a:1) : '',
        \ shellescape('call writefile(map(' . string(a:exprs) . ', "string(eval(v:val))"), "' . l:out . '")')))
  return filereadable(l:out) ? map(readfile(l:out), 'eval(v:val)') : ['no output']
endfunction

let s:keys = [['n', 'gcc'], ['x', 'gc'], ['n', 'ys'], ['n', 'cs'], ['n', 'ds'], ['x', 'S'],
      \ ['n', ']c'], ['n', '[c'], ['n', '%'], ['x', '%'], ['o', 'ic'],
      \ ['n', '<Leader>m'], ['n', 'ga'], ['n', '<C-P>']]
let s:exprs = map(copy(s:keys), 'printf("maparg(%s, %s)", string(v:val[1]), string(v:val[0]))')

" default: all present
let s:r = s:probe('let g:cv_test_cfg = {}', s:exprs)
for s:i in range(len(s:keys))
  call TTrue(s:r[s:i] !=# '', 'default: ' . join(s:keys[s:i]) . ' mapped')
endfor

" mappings = 0: none of them, but the plugins work
let s:r = s:probe("let g:cv_test_cfg = {'extras': {'mappings': 0}}", s:exprs + [
      \ 'exists(":Mark") == 2 && exists(":SignifyToggle") == 2 && exists(":Files") == 2',
      \ '!empty(maparg("<Plug>(comment-toggle)", "n")) && !empty(maparg("<Plug>Dsurround", "n"))',
      \ ])
for s:i in range(len(s:keys))
  call TEqual(s:r[s:i], '', 'mappings=0: ' . join(s:keys[s:i]) . ' not mapped')
endfor
call TEqual(s:r[-2], 1, 'mappings=0: plugin commands still defined')
call TEqual(s:r[-1], 1, 'mappings=0: <Plug> mappings still defined')

" a user's mappings made before the plugins load are kept; the rest still map
let s:user = 'nnoremap gcc :echo "u1"<CR>| nnoremap ds :echo "u2"<CR>| noremap % :echo "u3"<CR>'
      \ . '| nnoremap ]c :echo "u4"<CR>'
let s:r = s:probe("let g:cv_test_cfg = {}", ['maparg("gcc", "n")', 'maparg("ds", "n")',
      \ 'maparg("%", "n")', 'maparg("%", "x")', 'maparg("%", "o")', 'maparg("]c", "n")',
      \ 'maparg("gc", "x")', 'maparg("ys", "n")', 'maparg("[c", "n")'], s:user)
call TEqual(s:r[0:5], [':echo "u1"<CR>', ':echo "u2"<CR>', ':echo "u3"<CR>', ':echo "u3"<CR>',
      \ ':echo "u3"<CR>', ':echo "u4"<CR>'], "user's gcc, ds, %, ]c kept")
call TTrue(s:r[6] !=# '' && s:r[7] !=# '' && s:r[8] !=# '', 'other plugin keys still mapped')

" A plugin whose library is off or missing is skipped with the reason
let s:r = s:probe("let g:cv_test_cfg = {'extras': {'disable': ['vim-ingo-library', 'fzf']}}",
      \ ['cavim#extras#status()', 'exists(":Mark")', 'exists(":Files")', 'exists(":Rg")'])
call TTrue(index(s:r[0], 'vim-mark:skipped (needs vim-ingo-library)') >= 0, 'vim-mark skipped without its library (' . string(s:r[0]) . ')')
call TTrue(index(s:r[0], 'fzf.vim:skipped (needs fzf)') >= 0, 'fzf.vim skipped without fzf')
call TEqual(s:r[1:], [0, 0, 0], 'their commands are not defined (no E117 later)')

" nothing on 'packpath': every extra missing, fzf's settings taken back
let s:empty = tempname()
call mkdir(s:empty)
let s:r = s:probe('autocmd SourcePre */plugin/cavim.vim let &packpath = ' . string(s:empty),
      \ ['cavim#extras#state("fzf")', 'cavim#extras#state("fzf.vim")',
      \  '$FZF_DEFAULT_COMMAND', '$RIPGREP_CONFIG_PATH', '$FZF_DEFAULT_OPTS'])
call TEqual(s:r, ['missing', 'skipped (needs fzf)', '', '', ''],
      \ 'fzf missing: no FZF / ripgrep variables left behind')

" enable = 0: empty status, reported as turned off
let s:r = s:probe("let g:cv_test_cfg = {'extras': {'enable': 0}}",
      \ ['cavim#extras#status()', 'cavim#extras#enabled()', 'execute("CvInfo") . join(getline(1, "$"))'])
call TEqual(s:r[0:1], [[], 0], 'enable=0: status empty, enabled() 0')
call TMatch(s:r[2], 'extras     : off (extras.enable = 0)', 'enable=0: :CvInfo says off')

" Signify's size exclusions
let s:dir = tempname()
call mkdir(s:dir)
let s:big = s:dir . '/big.sv'
let s:mine = s:dir . '/mine.sv'
call writefile([repeat('x', 60)], s:big)
call writefile([repeat('x', 60)], s:mine)
call cavim#config_set({'extras': {'signify_max_bytes': 40}})
let g:signify_skip_filename[resolve(s:mine)] = 1
execute 'edit' s:big
call TTrue(has_key(g:signify_skip_filename, resolve(s:big)), 'file over the limit skipped')
execute 'edit' s:mine
call TEqual(cavim#extras#signify_size_skipped(), [resolve(s:big)], 'only ours recorded as size-skipped')
enew
execute 'bwipeout' bufnr(s:big)
execute 'bwipeout' bufnr(s:mine)
call writefile(['x'], s:big)
call writefile(['x'], s:mine)
execute 'edit' s:big
call TFalse(has_key(g:signify_skip_filename, resolve(s:big)), 'shrunk file: signify back on')
execute 'edit' s:mine
call TTrue(has_key(g:signify_skip_filename, resolve(s:mine)), "user's own exclusion kept")
call TEqual(cavim#extras#signify_size_skipped(), [], 'nothing left recorded')

call TDone('test_extras_maps')

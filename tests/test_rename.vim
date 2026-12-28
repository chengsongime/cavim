" Settings and data from before the rename (lazyverilog-gvim -> Cavim) keep
" working; the new names win; two installed copies do not load twice.
execute 'source' fnameescape(expand('<sfile>:p:h') . '/lib.vim')

" --- settings ----------------------------------------------------------------
let s:saved = g:cavim
unlet g:cavim
let g:lazyverilog_gvim = {'qf_context': 7, 'eda': {'top': 'OLD_TOP'}}
call TEqual([cavim#config().qf_context, cavim#config().eda.top], [7, 'OLD_TOP'], 'g:lazyverilog_gvim is read')
call lazyverilog#config_set({'eda': {'filelist': 'a.f'}})
call TEqual([cavim#config().eda.top, cavim#config().eda.filelist], ['OLD_TOP', 'a.f'], 'lazyverilog#config_set() merges')
let g:cavim = {'qf_context': 9}
call TEqual(cavim#config().qf_context, 9, 'g:cavim wins')
unlet g:lazyverilog_gvim
let g:cavim = s:saved

" --- data in the user's data directory ---------------------------------------
let s:data = tempname()
let $XDG_DATA_HOME = s:data
let s:root = '/proj/x'
let s:name = '/%proj%x.json'
call mkdir(s:data . '/lazyverilog-gvim/favorites', 'p')
let s:item = {'path': 'top.u_a', 'signal': 'clk'}
call writefile([json_encode({'root': s:root, 'items': [s:item]})], s:data . '/lazyverilog-gvim/favorites' . s:name)
call TEqual(cavim#fav#load(s:root), [s:item], 'favourites of the old name are read')
call mkdir(s:data . '/cavim/favorites', 'p')
call writefile([json_encode({'root': s:root, 'items': []})], s:data . '/cavim/favorites' . s:name)
call TEqual(cavim#fav#load(s:root), [], 'the new file wins')

let s:sid = matchstr(execute('filter /autoload.cavim.lintdelta\.vim/ scriptnames'), '\d\+')
if empty(s:sid)
  runtime autoload/cavim/lintdelta.vim
  let s:sid = matchstr(execute('filter /autoload.cavim.lintdelta\.vim/ scriptnames'), '\d\+')
endif
let s:Baseline = function('<SNR>' . s:sid . '_baseline', [s:root, {'key': 'k2', 'filelist': 'f2'}])
let s:old = '/' . call('<SNR>' . s:sid . '_old_key', [s:root]) . '.json'
call mkdir(s:data . '/lazyverilog-gvim/lint', 'p')
call writefile(['old'], s:data . '/lazyverilog-gvim/lint' . s:old)
call TEqual(readfile(s:Baseline()), ['old'], 'lint baseline of the old name is taken over')
call writefile(['new'], s:data . '/cavim/lint/k2.json')
call TEqual(readfile(s:Baseline()), ['new'], 'the new baseline is not overwritten')
call TEqual(readfile(s:data . '/lazyverilog-gvim/lint' . s:old), ['old'], 'the old file stays')

" --- an old copy that loaded first --------------------------------------------
let s:out = tempname()
call system(printf('%s -Nu NONE -i NONE -es --cmd %s -c %s -c %s -c "qa!" </dev/null',
      \ shellescape(v:progpath), shellescape('let g:loaded_lazyverilog_gvim = 1'),
      \ shellescape('source ' . g:cv_root . '/plugin/cavim.vim'),
      \ shellescape('call writefile([exists(":CvInfo"), execute("messages") =~# "old lazyverilog-gvim"], "' . s:out . '")')))
call TEqual(readfile(s:out), ['0', '1'], 'not loaded twice, and says why')


" --- an old copy that comes later in 'runtimepath' ----------------------------
let s:oldcopy = tempname()
call mkdir(s:oldcopy . '/plugin', 'p')
call writefile(["if exists('g:loaded_lazyverilog_gvim') | finish | endif", 'let g:old_ran = 1'], s:oldcopy . '/plugin/lazyverilog.vim')
call system(printf('%s -Nu %s -i NONE -es --cmd %s -c %s -c "qa!" </dev/null',
      \ shellescape(v:progpath), shellescape(g:cv_root . '/tests/minimal.vim'),
      \ shellescape('set rtp+=' . s:oldcopy),
      \ shellescape('call writefile([exists(":CvInfo"), exists("g:old_ran"), execute("messages") =~# "old lazyverilog-gvim is installed too"], "' . s:out . '")')))
call TEqual(readfile(s:out), ['2', '0', '1'], 'the old copy is reported and does not load')

call TDone('test_rename')

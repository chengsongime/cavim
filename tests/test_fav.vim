" Signal favourites per instance, per project, kept in the
" user's data directory; found again when lines move, stale when gone.
execute 'source' fnameescape(expand('<sfile>:p:h') . '/lib.vim')

let s:store = tempname()
call cavim#config_set({'favorites_dir': s:store})
let s:dir = TCopyFixture('tree_view')
execute 'edit' fnameescape(s:dir . '/top.sv')
call TTrue(TWaitForServer(), 'server ready')
sleep 600m
set columns=200
call cavim#tree#open(0, 1)
let s:tb = cavim#ui#find_buffer('CavimRtlTree')
function! s:jump(pat, how) abort
  call win_gotoid(cavim#ui#window_for_buffer(s:tb))
  call cursor(match(getbufline(s:tb, 1, '$'), a:pat) + 1, 1)
  call cavim#tree#jump(a:how)
endfunction

" --- the same signal in two instances: two favourites ------------------------
call s:jump('(u_a)', '')
let s:wa = win_getid()
call search('\<i_clk\>')
CvFav
call TMatch(execute('1messages'), 'Favourite added: top.u_core.u_a.i_clk', 'added for u_a')
call s:jump('(u_b)', 'split')
call search('\<i_clk\>')
CvFav
call TMatch(execute('1messages'), 'Favourite added: top.u_core.u_b.i_clk', 'added for u_b')
CvFav
call TMatch(execute('1messages'), 'Favourite removed: top.u_core.u_b.i_clk', 'second :cvfav removes')
CvFav
let s:root = resolve(s:dir)
call TEqual(map(cavim#fav#load(s:root), 'v:val.path . "." . v:val.signal'),
      \ ['top.u_core.u_a.i_clk', 'top.u_core.u_b.i_clk'], 'stored')
let s:file = glob(s:store . '/*.json')
call TTrue(filereadable(s:file) && s:file =~# 'tree_view', 'kept in the data directory, named by project root')
call TEqual(filter(glob(s:dir . '/**/*.json', 0, 1), 1), [], 'nothing written into the project')

" --- a new Vim reads them (restart) -------------------------------------------
let s:out = tempname()
call system(printf('%s -Nu %s -i NONE -es --cmd %s -c %s -c "qa!" </dev/null',
      \ shellescape(v:progpath), shellescape(g:cv_root . '/tests/minimal.vim'),
      \ shellescape("let g:cv_test_cfg = {'favorites_dir': '" . s:store . "'}"),
      \ shellescape('call writefile([len(cavim#fav#load("' . s:root . '"))], "' . s:out . '")')))
call TEqual(readfile(s:out), ['2'], 'another Vim sees both')

" --- the list: rows, filter, copy, jump ---------------------------------------
CvFavs
let s:lb = bufnr('%')
call TEqual(bufname(s:lb), 'CavimFavorites', 'list window')
call TEqual([winnr(), winwidth(0)], [winnr('$'), &columns], 'list: full width at the bottom')
call TMatch(getline(3), '^  top\.u_core\.u_a\.i_clk\s\+core/leaf\.sv:2$', 'row 1')
call TMatch(getline(4), '^  top\.u_core\.u_b\.i_clk\s\+core/leaf\.sv:2$', 'row 2')
call cursor(4, 1)
normal Y
call TEqual(getreg('"'), 'top.u_core.u_b.i_clk', 'Y copies path.signal')
let g:cavim.test_inputs = ['U_A']
normal f
call TEqual(len(getline(1, '$')), 3, 'filter (any case): one row')
call TMatch(getline(1), 'filter: U_A', 'filter shown')
let g:cavim.test_inputs = ['']
normal f
call TEqual(len(getline(1, '$')), 4, 'filter cleared')

" lines moved: found again by its text, the list and the store follow
call win_gotoid(s:wa)
call append(0, ['// one', '// two'])
call win_gotoid(bufwinid(s:lb))
CvFavs
call TMatch(getline(3), 'core/leaf\.sv:4$', 'moved line found again')
call cursor(3, 1)
execute "normal \<CR>"
call TEqual([expand('%:t'), line('.'), expand('<cword>')], ['leaf.sv', 4, 'i_clk'], 'Enter jumps to the signal')
call TEqual(get(w:, 'cavim_inst_path', {}).path, 'top.u_core.u_a', 'that window knows its instance path')

" the signal renamed: stale, shown and kept
call setline(4, substitute(getline(4), 'i_clk', 'i_ck', ''))
call win_gotoid(bufwinid(s:lb))
CvFavs
call TMatch(getline(3), '\[stale\]$', 'gone: marked stale')
call TEqual(get(cavim#fav#load(s:root)[0], 'stale', 0), 1, 'stale stored')
call cursor(3, 1)
normal d
call TEqual(map(cavim#fav#load(s:root), 'v:val.path'), ['top.u_core.u_b'], 'd removes it')

" --- another project: its own list ---------------------------------------------
let s:other = TCopyFixture('interface')
execute 'edit' fnameescape(s:other . '/m_top.sv')
CvFavs
call TMatch(getline(3), '(none; :cvfav on a signal adds one)', 'other project: empty list')
call TEqual(len(cavim#fav#load(s:root)), 1, 'first project untouched')

call TDone('test_fav')

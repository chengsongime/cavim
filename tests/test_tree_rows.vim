" A tree of thousands of rows (:RtlTree with rtltree.depth 99: 2.4 s for a CPU
" core): the rows, aligned or not, are what the nodes say, the colours of a row
" are found when it is shown, and no function runs once per row.
execute 'source' fnameescape(expand('<sfile>:p:h') . '/lib.vim')
set nomore columns=170
let s:dir = tempname()
call mkdir(s:dir, 'p')
call writefile(['[design]', 'vcode = "design.f"', '[rtltree]', 'show_file = true'], s:dir . '/lazyverilog.toml')
call writefile(['top.sv'], s:dir . '/design.f')
call writefile(['module top;'] + map(range(60), 'printf("bank u_%03d ();", v:val)') + ['endmodule',
      \ 'module bank;', 'leaf u_a ();', 'mid u_m ();', 'leaf leaf ();', 'endmodule',
      \ 'module mid;', 'leaf u_long_name ();', 'bank u_loop ();', 'endmodule', 'module leaf;', 'endmodule'], s:dir . '/top.sv')
execute 'edit' fnameescape(s:dir . '/top.sv')
call TTrue(TWaitForServer() && cavim#lsp#wait_parsed(bufnr('%')), 'ready')
let s:src = win_getid()
let s:uri = cavim#lsp#buffer_uri()

" The rows as they were drawn node by node: [guide, name, inst, file, marker].
function! s:walk(node, prefix, last, depth, out) abort
  call add(a:out, [a:depth ? a:prefix . (a:last ? '└─ ' : '├─ ') : '', a:node.name,
        \ empty(a:node.inst) || a:node.inst ==# a:node.name ? '' : '(' . a:node.inst . ')',
        \ '[' . cavim#tree#display_path(a:node.file, 'project') . ']',
        \ (get(a:node, 'recursive', 0) ? '<recursive>' : get(a:node, 'truncated', 0) ? '<truncated>' : '')
        \ . (get(a:node, 'remaining', 0) ? '[+' . a:node.remaining . ']' : '')])
  let l:n = len(a:node.children)
  for l:i in range(l:n)
    call s:walk(a:node.children[l:i], a:depth ? a:prefix . (a:last ? '   ' : '│  ') : '', l:i == l:n - 1, a:depth + 1, a:out)
  endfor
  return a:out
endfunction
function! s:pad(text, width) abort
  return a:text . repeat(' ', a:width - strdisplaywidth(a:text))
endfunction
function! s:want(rows, align) abort
  let l:name = max(map(copy(a:rows), 'strdisplaywidth(v:val[0] . v:val[1])'))
  let l:inst = max(map(copy(a:rows), 'strdisplaywidth(v:val[2])'))
  return map(copy(a:rows), {_, r -> a:align ? s:pad(r[0] . r[1], l:name) . ' ' . s:pad(r[2], l:inst) . '  ' . r[3]
        \ . (empty(r[4]) ? '' : '  ' . r[4])
        \ : r[0] . r[1] . (empty(r[2]) ? '' : ' ' . r[2]) . '  ' . r[3] . (empty(r[4]) ? '' : '  ' . r[4])})
endfunction

let s:log = tempname()
for s:depth in [99, 1]
  call cavim#config_set({'rtltree': {'depth': s:depth}})
  for s:align in [0, 1]
    call win_gotoid(s:src)
    let s:tree = cavim#lsp#execute('lazyverilog.rtlTree', [s:uri] + cavim#tree#view_args({'limits': {}, 'filter': ''})).result
    let s:rows = s:walk(s:tree, '', 1, 0, [])
    if s:depth == 99 && !s:align
      execute 'profile start' s:log
      profile func *
    endif
    execute 'RtlTree' s:align ? 'align' : 'noalign'
    if s:depth == 99 && !s:align
      profile stop
    endif
    let s:tb = cavim#ui#find_buffer('CavimRtlTree')
    call TEqual(getbufline(s:tb, 4, '$'), s:want(s:rows, s:align), printf('rows, depth %d, align %d', s:depth, s:align))
    call win_gotoid(cavim#ui#window_for_buffer(s:tb))
    call TEqual(map(range(4, 40), 'foldlevel(v:val)'), map(getbufvar(s:tb, 'cavim_rtltree_line_data')[3:39],
          \ 'v:val.depth + (v:val.loaded > 0)'), 'fold levels')
    " The colours on the screen.
    let s:seen = {}
    for s:m in getmatches()
      for s:pos in filter(map(range(1, 400), 'get(s:m, "pos" . v:val, [])'), 'len(v:val) == 3')
        let s:seen[s:m.group] = get(s:seen, s:m.group, []) + [strpart(getline(s:pos[0]), s:pos[1] - 1, s:pos[2])]
      endfor
    endfor
    let s:shown = map(copy(s:rows[: line('w$') - 4]), 'copy(v:val)')
    for [s:i, s:group] in [[0, 'Guide'], [1, 'Module'], [2, 'Instance'], [3, 'File'], [4, 'Marker']]
      let s:parts = filter(map(copy(s:shown), 'v:val[s:i]'), 'v:val !=# ""')
      call TEqual(get(s:seen, 'CavimRtlTree' . s:group, [])[: len(s:parts) - 1], s:parts, 'colours of ' . s:group)
    endfor
  endfor
endfor
call TTrue(s:rows[1][4] ==# '[+3]', 'more below: ' . string(s:rows[1]))

let s:calls = filter(map(split(join(readfile(s:log), "\n"), 'FUNCTION  '), '[matchstr(v:val, "^\\S*"), str2nr(matchstr(v:val, "Called \\zs\\d*"))]'),
      \ 'v:val[0] =~# "tree#\\|_render\\|_spans\\|_display_path\\|_node_fname" && v:val[0] !~# "foldexpr"')
call TTrue(len(s:calls) > 3, 'profile read')
call TEqual(filter(s:calls, 'v:val[1] > 122'), [], 'no function runs for each of the 361 rows')
call TDone('test_tree_rows')

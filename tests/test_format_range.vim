" Range formatting through the real user paths: :N,MFormat and a Visual
" selection + <leader>f (the buffer mapping).
execute 'source' fnameescape(expand('<sfile>:p:h') . '/lib.vim')

let s:dir = TCopyFixture('format')
execute 'edit' s:dir . '/m_bad.sv'
call TTrue(TWaitForServer(), 'server ready')
sleep 300m
let s:orig = getline(1, '$')

" Lines 4-12 are the always_ff block; header (1-3) and assign (13) stay as is.
let s:ff = search('^always_ff', 'n')
let s:end = search('^assign', 'n') - 1
call TEqual([s:ff, s:end], [4, 12], 'fixture layout')

" --- Visual selection + <leader>f -------------------------------------------
call TTrue(!empty(maparg('<leader>f', 'x')), '<leader>f mapped in Visual mode')
call cursor(s:ff, 1)
execute "normal V" . (s:end - s:ff) . "j\<Esc>"
call TEqual([line("'<"), line("'>")], [s:ff, s:end], 'visual selection marks')
execute "normal gv" . (exists('g:mapleader') ? g:mapleader : '\') . 'f'
let s:now = getline(1, '$')
call TEqual(s:now[0 : 2], s:orig[0 : 2], 'lines above the selection untouched')
call TEqual(s:now[-2 :], s:orig[-2 :], 'lines below the selection untouched')
" The server formats the range at its module-body depth (one level in).
call TEqual(s:now[s:ff - 1], '    always_ff @(posedge clk or negedge rst_n) begin', 'selected block re-indented')
call TEqual(s:now[s:ff], '        if (!rst_n) begin', 'nested if indented')
call TMatch(join(s:now, "\n"), "\n            a  <= '0;\n            bb <= '0;", 'assignments aligned inside the block')

" --- :N,MFormat on the untouched assign line --------------------------------
let s:al = search('^assign', 'n')
execute s:al . ',' . s:al . 'Format'
call TEqual(getline(s:al), '    assign o_data = a + bb;', ':N,MFormat formats that line')
call TEqual(getline(1), s:orig[0], 'header still untouched')

" --- whole file afterwards is consistent with a full format ------------------
let s:n = cavim#format('full', 1, line('$'))
call TNote('full format after ranges changed buffer: ' . s:n)
call TEqual(cavim#format('full', 1, line('$')), 0, 'full format is idempotent afterwards')

call TDone('test_format_range')

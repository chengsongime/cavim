" :Format — full-file formatting, idempotency, save-time formatting.
execute 'source' fnameescape(expand('<sfile>:p:h') . '/lib.vim')

let s:dir = TCopyFixture('format')
execute 'edit' s:dir . '/m_bad.sv'
call TTrue(TWaitForServer(), 'server ready')
sleep 300m

let s:n = cavim#format('full', 1, line('$'))
call TEqual(s:n, 1, 'first format changes the buffer')
let s:lines = getline(1, '$')
call TEqual(len(s:lines), 19, 'formatted line count (no trailing empty line)')
call TEqual(s:lines[0], 'module m_bad(', 'module header line')
call TMatch(s:lines[1], '^\s*input\s\+logic\s\+clk\s*,$', 'port declaration aligned')
call TMatch(join(s:lines, "\n"), 'always_ff @(posedge clk or negedge rst_n) begin', 'always_ff spacing')
call TMatch(join(s:lines, "\n"), "a  <= '0;", 'assignment alignment')

let s:n2 = cavim#format('full', 1, line('$'))
call TEqual(s:n2, 0, 'second format is a no-op (idempotent)')

" --- save-time formatting (textDocument/willSaveWaitUntil) -------------------
let s:dir2 = TCopyFixture('format')
execute 'edit!' s:dir2 . '/m_bad.sv'
call TTrue(TWaitForServer(), 'server ready (save fixture)')
sleep 400m
silent write
let s:disk = readfile(s:dir2 . '/m_bad.sv')
call TMatch(join(s:disk, "\n"), 'always_ff @(posedge clk or negedge rst_n) begin', 'format on save wrote formatted file')
call TTrue(len(s:disk) == 19, 'saved file has 19 lines')

call TDone('test_format')

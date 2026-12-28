" What a person meets who writes a module by hand, typed in a real terminal: snippets
" by <Tab>, undo of a snippet, a template left in another buffer, banners at
" 'textwidth', the message of a line after <Esc>.
execute 'source' fnameescape(expand('<sfile>:p:h') . '/lib.vim')

let s:dir = tempname()
call mkdir(s:dir)

function! s:drive(name, lines, steps) abort
  let l:file = s:dir . '/' . a:name
  if !empty(a:lines)
    call writefile(a:lines, l:file)
  endif
  let l:plan = {'file': l:file, 'steps': a:steps, 'out': l:file . '.out'}
  call writefile([json_encode(l:plan)], l:file . '.plan')
  let $CV_DRIVE_PLAN = l:file . '.plan'
  " (See test_extras_snippet: a FIFO for script(1), sh for the command.)
  let l:saved = [&shell, &shellcmdflag, &shellredir, &shellquote, &shellxquote]
  set shell=/bin/sh shellcmdflag=-c shellredir=>%s\ 2>&1 shellquote= shellxquote=
  try
    let l:fifo = tempname()
    call system('mkfifo ' . shellescape(l:fifo))
    call system(printf('TERM=xterm timeout 70 script -qec %s /dev/null <>%s >/dev/null 2>&1',
          \ shellescape(printf('%s -Nu %s -i NONE -S %s', v:progpath,
          \ g:cv_root . '/tests/minimal.vim', g:cv_root . '/tests/drive_typing.vim')), shellescape(l:fifo)))
  finally
    let [&shell, &shellcmdflag, &shellredir, &shellquote, &shellxquote] = l:saved
  endtry
  return filereadable(l:plan.out) ? json_decode(readfile(l:plan.out)[0]) : {'seen': ['no output'], 'text': []}
endfunction

let s:module = ['module M (input logic clk);', '    logic a;', '', 'endmodule']

" <Tab> after the name of a snippet that stands alone on its line; u takes the snippet
" back and leaves what was typed before it.
let s:r = s:drive('tab.sv', s:module, [
      \ ['', ":set sw=4 et sts=4\<CR>3Gccassign a = clk;\<CR>comb"],
      \ ['getline(4) =~# "comb$"', "\<Tab>"],
      \ ['mode() ==# "s" || line("$") > 5', '=getline(4)'],
      \ ['', "\<Esc>\<Esc>"],
      \ ['mode() ==# "n"', 'u'],
      \ ['line("$") == 5', '=map(getline(3, 4), "trim(v:val)")'],
      \ ['', "Gocomb x"],
      \ ['getline("$") =~# "comb x$"', "\<Tab>y\<Esc>"],
      \ ['mode() ==# "n" && getline("$") =~# "y$"', '=getline("$")']])
call TMatch(s:r.seen[0], '^    always_comb', '<Tab> expands the name of a snippet')
call TEqual(s:r.seen[1], ['assign a = clk;', 'comb'], 'u takes back the snippet only')
call TMatch(s:r.seen[2], '^comb x\s\+y$', 'a word with something before it: a plain tab')

" The fields of a template, while the one of another buffer still waits.
let s:r = s:drive('first.sv', [], [
      \ ['mode() ==# "s"', "First\<Esc>:e " . s:dir . "/second.sv\<CR>"],
      \ ['mode() ==# "s" && expand("%:t") ==# "second.sv"', "Second one"],
      \ ['search("Second one", "nw") > 0', "\<Tab>"],
      \ ['mode() ==# "s"', '=[expand("%:t"), matchstr(join(getline(1, "$"), "\n"), "Second one[^\n]*"), match(getline(1, "$"), "First")]'],
      \ ['', "\<Esc>:b first.sv\<CR>"],
      \ ['expand("%:t") ==# "first.sv"', '=match(getline(1, "$"), "Second one")']])
call TEqual(s:r.seen, [['second.sv', 'Second one', -1], -1], '<Tab> goes on in the new template, the other buffer stays as it is')

" A banner typed longer than 'textwidth'.
let s:r = s:drive('banner.sv', s:module, [
      \ ['', ":set tw=40\<CR>3Gcc// ---- Result " . repeat('-', 40) . "\<Esc>"],
      \ ['mode() ==# "n"', "o// words that are longer than the width of a text line\<Esc>"],
      \ ['mode() ==# "n"', '=line("$")'],
      \ ['', "GO// one\<CR>// two\<Esc>kJ"],
      \ ['getline(line("$") - 1) =~# "two"', '=trim(getline(line("$") - 1))']])
call TMatch(s:r.text[2], '^\s*// ---- Result -\{40,}$', 'the dashes stay behind their title')
call TEqual(s:r.seen, [6, '// one two'], 'words are still wrapped; J leaves one //')

" The status line while one types, the message of the line after <Esc>.
let s:row = 'join(map(range(1, 60), "screenstring(&lines, v:val)"), "")'
let s:r = s:drive('message.sv', s:module, [
      \ ['', ":set ls=2 stl=%{cavim#ui#status_diag()}\<CR>3Gccassign a = = clk;"],
      \ ['join(map(range(1, 9), "screenstring(&lines - 1, v:val)"), "") =~# "E:"', '=mode()'],
      \ ['', "\<Esc>"],
      \ [s:row . ' =~# "^E> "', '=line(".")'],
      \ ['', ":echo 'kept'\<CR>"],
      \ [s:row . ' =~# "^kept"', ":call cavim#diagline#updated()\<CR>:echo 'kept'\<CR>"],
      \ ['', '=execute("call cavim#diagline#updated()") . ' . s:row]])
call TEqual(s:r.seen[0:1], ['i', 3], 'new diagnostics show in the status line in Insert mode, and their message after <Esc>')
call TMatch(get(s:r.seen, 2, ''), '^kept', 'the result of a command stays')

" An instance written by :CvInst: <Tab> selects the nets of its ports one by one, <S-Tab>
" goes back, and the last <Tab> leaves the instance.
call writefile(['[design]', 'vcode = "files.f"', '[format]', 'indent_size = 4', '[format.instance]', 'align = true'], s:dir . '/lazyverilog.toml')
call writefile(['leaf.sv', 'inst.sv'], s:dir . '/files.f')
call writefile(['module LEAF (', '    input  logic clk,', '    input  logic long_name,', '    output logic q', ');', '    assign q = clk;', 'endmodule'], s:dir . '/leaf.sv')
let s:sel = 'mode() ==# "s" && line(".") == '
let s:r = s:drive('inst.sv', s:module, [
      \ ['index(cavim#inst#modules(), "LEAF") >= 0', ":set sw=4 et sts=4\<CR>3G:CvInst LEAF U_A\<CR>"],
      \ ['getline(4) =~# "LEAF U_A ("', "cwU_LEAF_0\<Tab>"],
      \ [s:sel . '5', "\<Tab>"],
      \ [s:sel . '6', "en\<Tab>"],
      \ [s:sel . '7', '\<S-Tab>'],
      \ [s:sel . '6', "a\<Tab>"],
      \ [s:sel . '7', "\<Tab>"],
      \ ['mode() ==# "i" && line(".") == 8', '=col(".") == col("$")'],
      \ ['', " //\<Tab>x\<Esc>"],
      \ ['mode() ==# "n"', '=getline(8)']])
call TEqual(map(s:r.text[3 : 6], 'substitute(v:val, "\\s\\+", " ", "g")'), [' LEAF U_LEAF_0 (', ' .clk (clk ),', ' .long_name (a),', ' .q (q )'], '<Tab> goes from the name of the instance through its ports')
call TEqual(s:r.seen[0], 1, 'after the last port it goes behind the instance')
call TMatch(s:r.seen[1], '^\s*); //\s\+x$', 'and is a plain tab again')

" Lines written above the instance move it: <Tab> goes on.  Away from the instance
" it is a plain tab.
let s:r = s:drive('inst.sv', s:module, [
      \ ['index(cavim#inst#modules(), "LEAF") >= 0', ":set sw=4 et sts=4\<CR>3G:CvInst LEAF U_A\<CR>"],
      \ ['getline(4) =~# "LEAF U_A ("', "cwU_B\<Tab>"],
      \ [s:sel . '5', "\<Esc>2Go// one\<CR>// two\<Tab>x\<Esc>"],
      \ ['mode() ==# "n" && getline(4) =~# "x$"', "6G$i\<Tab>"],
      \ [s:sel . '7', "a\<Tab>"],
      \ [s:sel . '8', '\<S-Tab>'],
      \ [s:sel . '7', "\<Esc>"],
      \ ['mode() ==# "n"', '=getline(4)']])
call TEqual(map(s:r.text[5 : 8], 'substitute(v:val, "\\s\\+", " ", "g")'), [' LEAF U_B (', ' .clk (a),', ' .long_name (long_name),', ' .q (q )'], '<Tab> goes on after an edit above the instance')
call TMatch(get(s:r.seen, 0, ''), '^\s*// two\s\+x$', 'a plain tab above it')
" The parameters are stops too, and the blanks inside ( net ) stay.
call writefile(['[design]', 'vcode = "files.f"', '[format]', 'indent_size = 4', '[format.instance]', 'space_inside_paren = true', '[autoinst]', 'parameters = "all"'], s:dir . '/lazyverilog.toml')
call writefile(['module LEAF #(parameter W = f(1), parameter D = 8) (', '    input  logic clk,', '    output logic long_name', ');', 'endmodule'], s:dir . '/leaf.sv')
let s:r = s:drive('inst.sv', s:module, [
      \ ['index(cavim#inst#modules(), "LEAF") >= 0', ":set sw=4 et sts=4\<CR>3G:CvInst LEAF U_A\<CR>"],
      \ ['getline(4) =~# "LEAF #(.*U_A("', "cwU_B\<Tab>"],
      \ [s:sel . '5', '\<S-Tab>'],
      \ ['mode() ==# "s" && getline(4)[col(".") - 3 :] =~# "^U_B"', '\<S-Tab>'],
      \ ['mode() ==# "s" && getline(4)[: col(".") - 1] =~# "\\.D( 8$"', '\<S-Tab>'],
      \ ['mode() ==# "s" && getline(4)[: col(".") - 1] =~# "\\.W( f(1)$"', "32\<Tab>"],
      \ ['mode() ==# "s" && getline(4)[: col(".") - 1] =~# "\\.D( 8$"', "4\<Tab>\<Tab>"],
      \ [s:sel . '5', "clock\<Esc>"],
      \ ['mode() ==# "n"', '=1']])
call TEqual(map(s:r.text[3 : 5], 'substitute(v:val, "\\s\\+", " ", "g")'), [' LEAF #(.W( 32 ), .D( 4 )) U_B(', ' .clk( clock ),', ' .long_name( long_name )'], '<Tab> goes through parameters on one line, the blanks stay')

call TDone('test_typing_keys')

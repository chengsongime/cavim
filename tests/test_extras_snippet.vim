" Code templates through vim-vsnip: our snippet library (snippets/*.json),
" the server's snippet completions, <C-j>/<Tab> keys and new-file templates.
execute 'source' fnameescape(expand('<sfile>:p:h') . '/lib.vim')

let s:dir = TCopyFixture('extras')
call TEqual(cavim#extras#state('vim-vsnip'), 'loaded', 'vim-vsnip loaded')
let s:opts = LspOptionsGet()
call TTrue(s:opts.snippetSupport && s:opts.vsnipSupport, 'yegappan/lsp snippet + vsnip support on')

" ---- library rules ------------------------------------------------------------
" Keyword-named snippets belong to the server (lazyverilog-lsp v2.3.2
" SnippetProvider); ours must not show up as duplicates beside them.
let s:server = ['module', 'interface', 'package', 'class', 'function', 'task',
      \ 'always_ff', 'always_comb', 'always_latch', 'covergroup', 'generate',
      \ 'case', 'for', 'foreach']
let s:lib = {}
for s:ft in ['verilog', 'systemverilog']
  let s:lib[s:ft] = json_decode(join(readfile(g:cv_root . '/snippets/' . s:ft . '.json'), "\n"))
  let s:prefixes = []
  for s:sn in values(s:lib[s:ft])
    call extend(s:prefixes, s:sn.prefix)
  endfor
  call TEqual(len(s:prefixes), len(uniq(sort(copy(s:prefixes)))), s:ft . ': prefixes unique')
  call TEqual(filter(copy(s:prefixes), 'index(s:server, v:val) >= 0'), [],
        \ s:ft . ': no prefix repeats a server snippet')
endfor
call TTrue(len(s:lib.verilog) >= 14 && len(s:lib.systemverilog) >= 25, 'library size')
call TEqual(filter(keys(s:lib.verilog), '!has_key(s:lib.systemverilog, v:val)'), [],
      \ 'every Verilog snippet has an SV variant')

" ---- every snippet expands to code the server parses -----------------------------
" UVM is not available here: stub the macros the UVM snippets use.
let s:uvm_stubs = ['`define uvm_object_utils(T)', '`define uvm_component_utils(T)',
      \ '`define uvm_do(R)', '`define uvm_fatal(I, M) begin end', '`define uvm_error(I, M) begin end']
let s:bad = []
for s:ft in ['verilog', 'systemverilog']
  for [s:name, s:sn] in items(s:lib[s:ft])
    let s:file = printf('%s/snip_%s_%s.%s', s:dir, s:ft, s:name, s:ft ==# 'verilog' ? 'v' : 'sv')
    " Existing (empty) file: a new one would get the new-file template first.
    call writefile([], s:file)
    execute 'edit' fnameescape(s:file)
    let s:top = s:sn.body[0] =~# '^\%(module\|class\|interface\|`timescale\)'
    call setline(1, s:uvm_stubs + (s:top ? [''] : ['module t;', '', 'endmodule']))
    call cursor(len(s:uvm_stubs) + (s:top ? 1 : 2), 1)
    call vsnip#anonymous(join(s:sn.body, "\n"))
    call feedkeys("\<Esc>", 'xt')
    let s:text = join(getline(1, '$'), "\n")
    if s:text =~# '\%(^\|[^\\]\)\$\%(\d\|{\)'
      call add(s:bad, s:ft . '/' . s:name . ': unexpanded field')
    endif
    silent write
    call TWaitForServer()
    let s:res = cavim#lsp#execute('lazyverilog.lint', [cavim#lsp#buffer_uri()])
    let s:errs = filter(cavim#lint#decode(s:res.result, expand('%:p')), 'v:val.type ==# "E"')
    if !s:res.ok || !empty(s:errs)
      call add(s:bad, s:ft . '/' . s:name . ': ' . string(map(s:errs, 'v:val.lnum . ":" . v:val.text')))
    endif
  endfor
endfor
call TEqual(s:bad, [], 'all snippets expand to error-free code')

" ---- typing in a real terminal (tests/drive_complete.vim under script(1)) ---------
" Headless feedkeys() cannot reproduce the completion popup that opens while
" typing a prefix; drive a Vim in a pty instead.
function! s:drive(case) abort
  let l:file = printf('%s/drive_%s.sv', s:dir, a:case)
  if a:case ==# 'template'
    " A new file, so the template is expanded on opening.
    call delete(l:file)
  else
    call writefile(['module m (input logic clk);', '  logic a;', '', 'endmodule'], l:file)
  endif
  let $CV_DRIVE_FILE = l:file
  let $CV_DRIVE_CASE = a:case
  let $CV_DRIVE_OUT = l:file . '.out'
  " script(1) from util-linux 2.23 (CentOS 7) stops when its stdin reaches
  " EOF.  A FIFO opened read-write never delivers data and never ends.
  " The command is sh syntax; users' 'shell' may be tcsh.
  let l:saved = [&shell, &shellcmdflag, &shellredir, &shellquote, &shellxquote]
  set shell=/bin/sh shellcmdflag=-c shellredir=>%s\ 2>&1 shellquote= shellxquote=
  try
    let l:fifo = tempname()
    call system('mkfifo ' . shellescape(l:fifo))
    call system(printf('TERM=xterm timeout 70 script -qec %s /dev/null <>%s >/dev/null 2>&1',
          \ shellescape(printf('%s --cmd "let g:cv_test_cfg = {''auto_complete'': 1}" -Nu %s -i NONE -S %s', v:progpath,
          \ g:cv_root . '/tests/minimal.vim', g:cv_root . '/tests/drive_complete.vim')),
          \ shellescape(l:fifo)))
  finally
    let [&shell, &shellcmdflag, &shellredir, &shellquote, &shellxquote] = l:saved
  endtry
  return filereadable($CV_DRIVE_OUT) ? readfile($CV_DRIVE_OUT) : ['no output from driver']
endfunction

" Our snippet: listed in the popup, <C-j> expands, <Tab> fills fields,
" repeated fields follow, <Tab> outside a snippet is a plain tab.
let s:r = s:drive('keys')
call TNote('keys driver ' . (s:r[-1] =~# '^retries=' ? remove(s:r, -1) : 'no retry log'))
call TEqual(s:r[0], 'ready=1', 'keys: server ready')
call TMatch(get(s:r, 1, ''), 'ffar/S/\[v\] Flop, async active-low reset (rule 4: <= #DLY)',
      \ 'library snippet offered in the completion popup, with its description')
call TEqual(get(s:r, 2, ''), 'mode=s', '<C-j> expands and selects the first field')
" The module had no DLY: <C-j> adds the parameter its <= #DLY needs (rule 4)
" after the module header, as AutoFF does, before the snippet expands.
call TEqual(s:r[3:], ['module m (input logic clk);', '  parameter DLY = 0.1;', '  logic a;',
      \ '  always_ff @(posedge clk_i or negedge arst_n) begin',
      \ "  \tif (!arst_n) begin",
      \ "  \t\tcnt_q <= #DLY '0;",
      \ "  \tend",
      \ "  \telse begin",
      \ "  \t\tcnt_q <= #DLY in_data;",
      \ "  \tend",
      \ '  end', 'endmodule', "\tx"], 'fields filled and mirrored (noexpandtab: tabs); plain <Tab> elsewhere')

" The server's snippet completion (yegappan/lsp alone inserts only the label).
let s:r = s:drive('server')
call TNote('server driver ' . (s:r[-1] =~# '^retries=' ? remove(s:r, -1) : 'no retry log'))
call TEqual(s:r[0], 'ready=1', 'server: ready')
call TMatch(get(s:r, 1, ''), 'always_ff/S', 'server offers the always_ff snippet')
call TEqual(get(s:r, 2, ''), 'mode=s', 'accepting it starts a snippet session')
call TEqual(s:r[3:], ['module m (input logic clk);', '  logic a;',
      \ '  always_ff @(posedge clk_i or negedge rst_n) begin', '      ', '  end', 'endmodule'],
      \ 'server snippet body expanded')

" The new-file template typed field by field in a real terminal:
" re-padding the field-3 banner when insert mode ends must not end the
" snippet session, or the next <Tab> inserts a tab instead of jumping.
let s:r = s:drive('template')
call TNote('template driver ' . (s:r[-1] =~# '^retries=' ? remove(s:r, -1) : 'no retry log'))
call TEqual(s:r[0:1], ['ready=1', 'mode=s'], 'template: expanded, first field selected')
let s:t = s:r[2:]
call TEqual(get(s:t, 8, ''), '//   Simple DMA', 'template: description field')
call TEqual(get(s:t, 15, ''), 'module DRIVE_TEMPLATE #(', 'template: module name kept')
call TEqual(get(s:t, 21, ''), '    // ---- AXI slave ' . repeat('-', 80 - 22), 'template: interface banner filled and re-padded to 80')
call TEqual(get(s:t, 33, ''), '// Descriptor fetch', 'template: block field reached with <Tab>')
call TEqual(filter(copy(s:t), 'v:val =~# "\\t"'), [], 'template: no literal tab typed')

" The loop above leaves the last expansion's vsnip session and its pending
" select-mode keys behind; finish them so they do not run inside the next one.
call feedkeys("\<Esc>", 'xt')
call vsnip#deactivate()

" ---- new-file templates -----------------------------------------------------------
function! s:keys(k) abort
  call feedkeys(a:k, 'xt')
  " vsnip finishes from 0 ms timers: let them run.
  for l:i in range(5)
    sleep 20m
    call feedkeys('', 'x')
  endfor
endfunction
execute 'edit' fnameescape(s:dir . '/new_top.sv')
call TEqual(getline(1, 5), [repeat('/', 2) . ' ' . repeat('=', 77),
      \ '// File        : new_top.sv', '// Module      : NEW_TOP', '// Project     : TODO', '// Author      : ' . $USER], 'header filled in')
call TEqual(getline(16), 'module NEW_TOP #(', 'module named after the file, upper case (rule 1)')
call s:keys("my fifo\<Esc>")
call TEqual(getline(9), '//   my fifo', 'first field is the description')
bwipeout!
execute 'edit' fnameescape(s:dir . '/new_pkg.svh')
call TEqual(getline(15, 16), ['`ifndef NEW_PKG_SVH', '`define NEW_PKG_SVH'], '.svh gets an include guard')
call feedkeys("\<Esc>", 'xt')
bwipeout!
call cavim#config_set({'extras': {'author': 'Jane Doe'}})
execute 'edit' fnameescape(s:dir . '/new_v.v')
call TEqual([getline(5), getline(13)], ['// Author      : Jane Doe', '//   1.0      ' . strftime('%Y-%m-%d') . '  Jane Doe    Initial version'], 'extras.author used')
call TEqual(getline(20), '    input  wire                  clk,', '.v template uses Verilog types')
call feedkeys("\<Esc>", 'xt')
bwipeout!
call cavim#config_set({'extras': {'new_file_template': 0}})
execute 'edit' fnameescape(s:dir . '/new_off.sv')
call TEqual(getline(1, '$'), [''], 'new_file_template=0: empty buffer')
bwipeout!
execute 'edit' fnameescape(s:dir . '/align.sv')
call TEqual(getline(1), 'module top (', 'existing files are never templated')

call TDone('test_extras_snippet')

" scripts/check-format-corpus.sh: the source tree is never
" written (links, config link, nested work dir), setup problems stop before
" anything is formatted, and the checks catch what whitespace-stripping
" misses (joined tokens, string and comment changes, a second run failing).
" A stub formatter makes each case deterministic; the real lazyverilog-fmt
" runs once when it can be found.
execute 'source' fnameescape(expand('<sfile>:p:h') . '/lib.vim')

let s:script = g:cv_root . '/scripts/check-format-corpus.sh'
let s:base = TCopyFixture('format')
let s:n = 0

" Stub formatter: rewrites the file in place according to $STUB_MODE.
let s:stub = s:base . '/stub-fmt'
call writefile(['#!/bin/sh',
      \ 'for f; do [ "$f" = -i ] || file=$f; done',
      \ 'case "$STUB_MODE" in',
      \ '  ok)       sed -i "s/    */ /g" "$file" ;;',
      \ '  join)     sed -i "/\/\/ join me$/{N;s/\n/ /}" "$file" ;;',
      \ '  string)   sed -i "s/\"a  b\"/\"a b\"/" "$file" ;;',
      \ '  merge)    sed -i "s/else begin/elsebegin/" "$file" ;;',
      \ '  dedent)   sed -i "s/^ *//" "$file" ;;',
      \ '  literal)  sed -i "s/h  *0/h0/" "$file" ;;',
      \ '  second)   case "$file" in *.cv2.*) echo "boom" >&2; exit 3 ;; esac; sed -i "s/    */ /g" "$file" ;;',
      \ 'esac'], s:stub)
call setfperm(s:stub, 'rwxr-xr-x')

let s:sample = ['module m;', '    logic   a;   // keep',
      \ '    initial $display("a  b");', '    always_comb begin', '        if (a) a = 1;',
      \ '        else begin a = 0; end   // join me', '        a = a;', '    end', 'endmodule']

" A new source tree under the scratch dir: {relative path: lines}.
function! s:tree(files) abort
  let s:n += 1
  let l:dir = s:base . '/src' . s:n
  for [l:rel, l:lines] in items(a:files)
    call mkdir(fnamemodify(l:dir . '/' . l:rel, ':h'), 'p')
    call writefile(l:lines, l:dir . '/' . l:rel)
  endfor
  return l:dir
endfunction

" Run the script; returns [exit status, output, report lines].
function! s:run(src, work, mode, ...) abort
  let l:env = 'STUB_MODE=' . a:mode . ' CAVIM_FMT=' . shellescape(a:0 > 1 ? a:2 : s:stub)
  let l:out = system(printf('%s /bin/bash %s %s %s %s 2>&1', l:env, shellescape(s:script),
        \ shellescape(a:src), shellescape(a:work), a:0 && !empty(a:1) ? shellescape(a:1) : ''))
  let l:rc = v:shell_error
  let l:report = filereadable(a:work . '/report.txt') ? readfile(a:work . '/report.txt') : []
  return [l:rc, l:out, l:report]
endfunction

" Checksum of every file under a:dir, following links.
function! s:sum(dir) abort
  return system('cd ' . shellescape(a:dir) . ' && find -L . -type f -print0 | sort -z | xargs -0 -r sha256sum | sha256sum')
endfunction

" ---- clean run ---------------------------------------------------------------
let s:src = s:tree({'rtl/m.sv': s:sample, 'lazyverilog.toml': ['[format]']})
let [s:rc, s:out, s:rep] = s:run(s:src, s:base . '/w-ok', 'ok')
call TEqual(s:rc, 0, 'whitespace-only formatter: exit 0')
call TMatch(s:out, 'tokens changed: *0', 'summary lists the token check')
call TMatch(s:out, 'source tree unchanged: *yes', 'summary confirms the source is unchanged')
call TEqual(readfile(s:src . '/rtl/m.sv'), s:sample, 'source file untouched')

" ---- a blank inside a based literal is not a token change ----------------------
let s:src = s:tree({'m.sv': ['module m;', "    parameter P = 6'h    0;", 'endmodule']})
let [s:rc, s:out, s:rep] = s:run(s:src, s:base . '/w-literal', 'literal')
call TEqual([s:rc, s:rep], [0, []], "6'h 0 and 6'h0 are the same: " . s:out)

" ---- links in the source: nothing is written through them ---------------------
let s:outside = s:tree({'real.sv': s:sample, 'real.toml': ['[format]', 'indent_size = 2']})
let s:src = s:tree({'rtl/own.sv': s:sample})
call system(printf('ln -s %s %s && ln -s %s %s', shellescape(s:outside . '/real.sv'),
      \ shellescape(s:src . '/rtl/linked.sv'), shellescape(s:outside . '/real.toml'),
      \ shellescape(s:src . '/lazyverilog.toml')))
let s:cfg = s:base . '/given.toml'
call writefile(['[format]', 'indent_size = 4'], s:cfg)
let s:before = [s:sum(s:src), s:sum(s:outside)]
let [s:rc, s:out, s:rep] = s:run(s:src, s:base . '/w-links', 'ok', s:cfg)
call TEqual(s:rc, 0, 'links: exit 0')
call TMatch(s:out, 'files: 2 ', 'links: the linked file is checked too')
call TEqual([s:sum(s:src), s:sum(s:outside)], s:before, 'links: source and link targets unchanged')
call TEqual(readfile(s:outside . '/real.toml'), ['[format]', 'indent_size = 2'], 'links: linked config not overwritten')
call TEqual(readfile(s:base . '/w-links/formatted/lazyverilog.toml'), readfile(s:cfg), 'links: given config used in the copy')
call TEqual(system('find ' . shellescape(s:base . '/w-links') . ' -type l | wc -l') + 0, 0, 'links: copies hold no links')

" ---- links to nothing that are not sources (real trees have them): skipped and
" listed, not fatal; a source file linking to nothing stops the run (below) ------
let s:src = s:tree({'rtl/m.sv': s:sample, 'boot/keep.h': ['x']})
call system(printf('ln -s missing.dts %s && ln -s ../nowhere/info.h %s',
      \ shellescape(s:src . '/boot/ariane.dts'), shellescape(s:src . '/boot/info.h')))
let s:before = s:sum(s:src)
let [s:rc, s:out, s:rep] = s:run(s:src, s:base . '/w-dangling', 'ok')
call TEqual(s:rc, 0, 'dangling links: exit 0 (' . s:out . ')')
call TMatch(s:out, 'files: 1 ', 'dangling links: the real file is checked')
call TMatch(s:out, 'dangling links skipped: *2 ', 'dangling links: counted in the summary')
call TEqual(filter(copy(s:rep), 'v:val =~# "^DANGLING"'), ['DANGLING boot/ariane.dts (link to nothing; not copied)',
      \ 'DANGLING boot/info.h (link to nothing; not copied)'], 'dangling links: listed in the report')
call TEqual(readfile(s:base . '/w-dangling/orig/boot/keep.h'), ['x'], 'dangling links: other files still copied')
call TEqual(system('find ' . shellescape(s:base . '/w-dangling') . ' -type l | wc -l') + 0, 0, 'dangling links: copies hold no links')
call TEqual(s:sum(s:src), s:before, 'dangling links: source unchanged')
let [s:rc, s:out, s:rep] = s:run(s:tree({'rtl/m.sv': s:sample}), s:base . '/w-plain', 'ok')
call TFalse(s:out =~# 'dangling', 'no dangling links: no summary line')

" ---- setup errors: exit 2, nothing formatted ------------------------------------
let s:src = s:tree({'m.sv': s:sample})
let [s:rc, s:out, s:rep] = s:run(s:src, s:src . '/work', 'ok')
call TEqual(s:rc, 2, 'work dir inside source: exit 2')
call TMatch(s:out, 'inside SRC_DIR', 'work dir inside source: explained')
call TFalse(isdirectory(s:src . '/work'), 'work dir inside source: not created')
let [s:rc, s:out, s:rep] = s:run(s:tree({'README': ['no rtl']}), s:base . '/w-empty', 'ok')
call TEqual(s:rc, 2, 'empty corpus: exit 2')
call TMatch(s:out, 'no \.sv', 'empty corpus: explained')
let s:src = s:tree({'m.sv': s:sample})
call system('ln -s ' . shellescape(s:base . '/missing.sv') . ' ' . shellescape(s:src . '/dangling.sv'))
let [s:rc, s:out, s:rep] = s:run(s:src, s:base . '/w-copy', 'ok')
call TEqual(s:rc, 2, 'copy failure (dangling link): exit 2')
call TMatch(s:out, 'failed\|incomplete', 'copy failure: explained')
call TEqual(s:rep, [], 'copy failure: nothing formatted')
call TMatch(s:out, 'dangling\.sv', 'copy failure: names the missing source')
call TFalse(isdirectory(s:base . '/w-copy'), 'copy failure: work dir not created')
let s:src = s:tree({'m.sv': s:sample})
call mkdir(s:base . '/w-exists')
let [s:rc, s:out, s:rep] = s:run(s:src, s:base . '/w-exists', 'ok')
call TEqual(s:rc, 2, 'existing work dir: exit 2')

" ---- checks the whitespace-stripped comparison misses ---------------------------
for [s:mode, s:what] in [['join', 'code joined onto a // comment'],
      \ ['string', 'spaces inside a string'], ['merge', 'keywords merged']]
  let s:src = s:tree({'m.sv': s:sample})
  let [s:rc, s:out, s:rep] = s:run(s:src, s:base . '/w-' . s:mode, s:mode)
  call TEqual(s:rc, 1, s:what . ': exit 1')
  call TMatch(join(s:rep, "\n"), '^TOKENS   m\.sv', s:what . ': reported as TOKENS')
  call TEqual(readfile(s:src . '/m.sv'), s:sample, s:what . ': source untouched')
endfor

" ---- several files at once: the counts and the order of the report -----------------
let s:files = {}
for s:i in range(30)
  let s:files[printf('d%d/f%02d.sv', s:i % 3, s:i)] = s:i % 5 == 0 ? s:sample : ['module n;', 'endmodule']
endfor
let $CV_FORMAT_JOBS = 7
let [s:rc, s:out, s:rep] = s:run(s:tree(s:files), s:base . '/w-many', 'merge')
let $CV_FORMAT_JOBS = ''
call TEqual(s:rc, 1, 'many files: exit 1')
call TMatch(s:out, 'files: 30   changed by format: 6 \_.*tokens changed: *6\n', 'many files: all are counted')
call TEqual(map(copy(s:rep), 'matchstr(v:val, "^TOKENS   \\zs[^:]*")'), sort(filter(keys(s:files), 's:files[v:val] is s:sample')), 'many files: reported in order')

" ---- second run fails ------------------------------------------------------------
let s:src = s:tree({'m.sv': s:sample})
let [s:rc, s:out, s:rep] = s:run(s:src, s:base . '/w-second', 'second')
call TEqual(s:rc, 1, 'second run error: exit 1')
call TMatch(join(s:rep, "\n"), 'ERROR    m\.sv (second run): boom', 'second run error: reported with its message')

" ---- optional parse check --------------------------------------------------------
let s:parse = s:base . '/stub-parse'
call writefile(['#!/bin/sh', 'grep -q "^logic" "$1" && exit 1', 'exit 0'], s:parse)
call setfperm(s:parse, 'rwxr-xr-x')
let s:src = s:tree({'m.sv': s:sample})
let $CV_CORPUS_PARSE = s:parse
let [s:rc, s:out, s:rep] = s:run(s:src, s:base . '/w-parse', 'dedent')
let $CV_CORPUS_PARSE = ''
call TEqual(s:rc, 1, 'parse check: exit 1')
call TMatch(join(s:rep, "\n"), '^PARSE    m\.sv', 'parse check: file reported')

" ---- the real formatter, when available ------------------------------------------
let s:real = ''
for s:cand in [$CAVIM_FMT, fnamemodify(cavim#lsp_path(), ':h') . '/lazyverilog-fmt',
      \ exepath('lazyverilog-fmt')] + glob(g:cv_root . '/build/stage/*/server/lazyverilog-fmt', 0, 1)
  if !empty(s:cand) && executable(s:cand)
    let s:real = s:cand
    break
  endif
endfor
if empty(s:real)
  call TNote('real formatter not found: skipped')
else
  let s:src = s:tree({'m_bad.sv': readfile(s:base . '/m_bad.sv'),
        \ 'lazyverilog.toml': readfile(s:base . '/lazyverilog.toml'), 'sample.sv': s:sample})
  let s:before = s:sum(s:src)
  let [s:rc, s:out, s:rep] = s:run(s:src, s:base . '/w-real', 'ok', '', s:real)
  call TEqual(s:rc, 0, 'real formatter: exit 0 (' . join(s:rep, ' | ') . ')')
  call TMatch(s:out, 'changed by format: 2', 'real formatter: both files formatted')
  call TEqual(s:sum(s:src), s:before, 'real formatter: source unchanged')
  call TNote('real formatter: ' . s:real)
endif

" Bundle entry point: cavim-format-check runs this script with
" the bundled formatter.  Outside the bundle it is not on PATH.
if !executable('cavim-format-check')
  call TNote('cavim-format-check not on PATH (not running from the bundle): launcher not checked')
else
  let s:src = s:tree({'sample.sv': s:sample})
  let s:before = s:sum(s:src)
  let s:work = s:base . '/w-launcher'
  let s:out = system('cavim-format-check ' . shellescape(s:src) . ' ' . shellescape(s:work) . ' 2>&1')
  call TEqual(v:shell_error, 0, 'cavim-format-check: exit 0 (' . s:out . ')')
  call TMatch(s:out, 'files: 1 \_.*source tree unchanged: *yes', 'cavim-format-check: summary')
  call TTrue(filereadable(s:work . '/summary.txt') && isdirectory(s:work . '/formatted'), 'cavim-format-check: summary and copies written')
  call TEqual(s:sum(s:src), s:before, 'cavim-format-check: source unchanged')
  call system('cavim-format-check')
  call TEqual(v:shell_error, 2, 'cavim-format-check without arguments: usage, exit 2')
endif

call TDone('test_format_corpus')

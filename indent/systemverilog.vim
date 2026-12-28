" cavim: copy of Vim 9.2's indent/systemverilog.vim (identical in
" 9.1) with fixes, marked "cavim" below: the comment counter leak,
" `ifdef/`else/`endif (column 0, invisible to the lines around them, as
" lazyverilog-fmt writes them), multi-line port lists / instances and closing
" braces; it matches case, whatever 'ignorecase' says.  It is found before
" $VIMRUNTIME's copy because this plugin comes first in 'runtimepath'.
" Licence: Vim licence (see :help license), as the original.
" Vim indent file
" Language:    SystemVerilog
" Maintainer:  kocha <kocha.lsifrontend@gmail.com>
" Last Change: 05-Feb-2017 by Bilal Wasim
"              03-Aug-2022 Improved indent

" Only load this indent file when no other was loaded.
if exists("b:did_indent")
  finish
endif
let b:did_indent = 1

setlocal indentexpr=SystemVerilogIndent()
setlocal indentkeys=!^F,o,O,0),0},=begin,=end,=join,=endcase,=join_any,=join_none
setlocal indentkeys+==endmodule,=endfunction,=endtask,=endspecify
setlocal indentkeys+==endclass,=endpackage,=endsequence,=endclocking
setlocal indentkeys+==endinterface,=endgroup,=endprogram,=endproperty,=endchecker
setlocal indentkeys+==else,0#,0&,0\|,0?,0<:>,0+,0-
setlocal indentkeys+==endgenerate,=endtable,=endprimitive,=endconfig
setlocal indentkeys+==`else,=`elsif,=`endif,=`ifdef,=`ifndef

let b:undo_indent = "setl inde< indk<"

" Only define the function once.
if exists("*SystemVerilogIndent")
  finish
endif

let s:cpo_save = &cpo
set cpo&vim

" ---------------------------------------------------------------------------
" cavim: Vim's rules look at the two lines above, so a level that a statement
" over several lines adds was never taken back, and a comment between two ports
" was one of the two lines.  Here a line goes below the line where the statement
" before it starts, as lazyverilog-fmt writes it; s:CvIndent() has the rules.
"
" What they want to know about a line depends on its text alone, without its
" names: the answers of s:CvJudge() are kept.
"  0 as the line to indent: 0 nothing special, 1 the end of a block, 2 endmodule,
"    3 starts with "begin", 4 goes to column 0, 5 starts with ) or }, 6 "else",
"    7 starts with an operator, 8 with a comma, 9 with "(" or "#("
"  1 how it ends: 0 a header, a macro, or not at all, 1 a statement or a block,
"    2 after an operator, 3 a comma, 4 a "(" or "{", 5 "begin", 6 a label
"  2 starts: 1 if, else, for, always ... that waits for its statement,
"    2 case, fork, generate ..., 3 a declaration with a body, 4 a module, 5 an import,
"    6 the labels of a case item
"  3 brackets it closes of earlier lines
"  4 1 opens a comment, 2 ends one in any case, 3 inside one
"  5 closes a block of an earlier line: 1 end, 2 endcase, 3 join, 4 endgenerate,
"    5 endspecify, 6 endtable, 7 `endif
"  6 no code: a comment, an attribute, a directive of the compiler
"  7 has an "if" that the next "else" can belong to
"  8 "begin"s it leaves open              9 the block of [5] that it opens
" 10 11 its row and column in s:cv_step as the last line of code and the one
"    before that, 9 if that needs a closer look
" 12 levels it goes back itself: 0, 1 an "end"; 4 to column 0, 9 a closer look
" 13 opens a level even as an item of a list: more than one bracket, or a block
let s:cv_lines = {}
" The same answers by the line as it is but for its indent, to find them without
" looking at it.
let s:cv_raw = {}

let s:cv_known = {}
for s:w in split('begin end case casez casex randcase endcase fork join join_any join_none generate endgenerate'
  \ . ' specify endspecify table endtable module macromodule endmodule function endfunction task endtask class'
  \ . ' endclass package endpackage sequence endsequence clocking endclocking interface endinterface covergroup'
  \ . ' endgroup property endproperty checker endchecker program endprogram primitive endprimitive config endconfig'
  \ . ' if else for while repeat do foreach forever final initial always always_comb always_ff always_latch'
  \ . ' or virtual static protected local pure extern import export default global automatic unique unique0 priority'
  \ . ' wait disable inside typedef assert assume cover restrict ifdef ifndef elsif endif define undef undefineall include'
  \ . ' timescale default_nettype resetall celldefine endcelldefine unconnected_drive nounconnected_drive pragma line'
  \ . ' begin_keywords end_keywords')
  let s:cv_known[s:w] = 1
endfor
let s:cv_ends = {'end': 1, 'endcase': 2, 'join': 3, 'join_any': 3, 'join_none': 3, 'endgenerate': 4, 'endspecify': 5, 'endtable': 6}
let s:cv_opens = {'case': 2, 'casez': 2, 'casex': 2, 'randcase': 2, 'fork': 3, 'generate': 4, 'specify': 5, 'table': 6}
let s:cv_cond = '^`\%(ifn\=def\|elsif\|else\|endif\)\>'
let s:cv_directive = '^`\%(define\|undef\|undefineall\|include\|timescale\|default_nettype\|resetall\|\%(end\)\=celldefine'
  \ . '\|\%(no\)\=unconnected_drive\|pragma\|line\|begin_keywords\|end_keywords\)\>'
let s:cv_waits = '`\@1<!\<\%(\%(if\|for\|while\|repeat\|foreach\)\s*\|\%(else\|do\|forever\|initial\|final\|always\w*\)\>'
  \ . '\s*\%(@\s*\*\=\|#\s*[a-z0-9.]*\)\=\s*\|repeat\s*@\s*\*\=\s*\)$'
let s:cv_declares = '^\%(\%(virtual\|static\|protected\|local\|automatic\)\s\+\)*'
  \ . '\%(function\|task\|class\|package\|sequence\|clocking\|interface\|property\|checker\|program\|primitive\|config\)\>'
  \ . '\|^\%(\w\+\s*:\s*\)\=covergroup\>\|^\%(default\|global\)\s\+clocking\>.*@'

function s:CvLine(line)
  let line = trim(a:line, " \t", 1)
  if has_key(s:cv_raw, line)
    return s:cv_raw[line]
  endif
  " (In a "gg=G", see SystemVerilogIndent(); not for what is typed.)
  let s:cv_misses = b:changedtick == s:cv_tick ? s:cv_misses + 1 : 0
  if s:cv_misses >= 20 || s:cv_misses && v:lnum > s:cv_ahead[1] && v:lnum < s:cv_ahead[1] + 50
    call s:CvAhead()
    if has_key(s:cv_raw, line)
      return s:cv_raw[line]
    endif
  endif
  let s:cv_raw[line] = s:CvJudge(s:CvAlike(line))
  return s:cv_raw[line]
endfunction

" text (lines) with one blank for several, no text in // comments and x for a
" name: first for what a capital, a digit or an underscore shows to be one,
" which is quick, ...
let s:cv_name = '\%#=1\C\<\%(always_\|join_\|default_n\|unconnected_\|nounconnected_\|begin_k\|end_k\|unique0\)\@!\w*[A-Z0-9_]\w*'
let s:cv_remark = '\%#=1\%(^\|[[:cntrl:]]\)\%([^"/[:cntrl:]]\|/[^/*[:cntrl:]]\)*//\zs[^[:cntrl:]]\+'
function s:CvAlike(text)
  return substitute(substitute(substitute(a:text, '[ \t]\+', ' ', 'g'), s:cv_remark, '', 'g'), s:cv_name, 'x', 'g')
endfunction

" ... then for all that is no word the rules know.
function s:CvJudge(line)
  if has_key(s:cv_lines, a:line)
    return s:cv_lines[a:line]
  endif
  let key = substitute(a:line, '\%#=1\w\+', '\=has_key(s:cv_known, submatch(0)) ? submatch(0) : "x"', 'g')
  if !has_key(s:cv_lines, key)
    let s:cv_lines[key] = s:CvFacts(key)
  endif
  let s:cv_lines[a:line] = s:cv_lines[key]
  return s:cv_lines[a:line]
endfunction

" [closing brackets without their opening one, opening ones without ...]
function s:CvPairs(text)
  let t = substitute(tr(a:text, '[]{}', '()()'), '[^()]\+', '', 'g')
  while stridx(t, '()') >= 0
    let t = substitute(t, '()', '', 'g')
  endwhile
  return [count(t, ')'), count(t, '(')]
endfunction

function s:CvFacts(line)
  let text = trim(a:line)
  let more = text[-1:] ==# '\'
  if more
    let text = trim(text[:-2])
  endif
  let directive = text[0] ==# '`' && text =~# s:cv_directive
  if text[0] ==# '`' && text =~# s:cv_cond || directive && more
    " An `else opens and closes, `ifdef A a `else b `endif on one line does not.
    let open = directive ? 0 : count(text, '`ifdef') + count(text, '`ifndef') - count(text, '`endif')
    let else = !directive && !open && text =~# '^`els'
    return [4, 0, 0, 0, 0, open < 0 || else ? 7 : 0, 1, 0, 0, open > 0 || else ? 7 : 0, 9, 9, more || else ? 9 : 4, 0]
  endif
  " Without strings, comments and attributes.
  let comment = 0
  if text =~# '["/]\|\*/\|(\*'
    let text = substitute(text, '"\%(\\.\|[^"\\]\)*"\|//.*$\|/\*.\{-}\*/', '\=submatch(0)[0] ==# "\"" ? "\"\"" : " "', 'g')
    let to = strridx(text, '*/')
    if to >= 0 && text !~# '@\s*(\*/'
      let comment = trim(text[to + 2 :]) ==# '' ? 2 : 3
      let text = text[to + 2 :]
    endif
    let from = stridx(text, '/*')
    if from >= 0
      let comment = 1
      let text = strpart(text, 0, from)
    endif
    let text = trim(substitute(text, '(\*\s*[^ )*].\{-}\*)', ' ', 'g'))
  endif
  if text ==# '' || directive
    return [0, 0, 0, 0, comment, 0, 1, 0, 0, 0, 9, 9, comment || more ? 9 : 0, 0]
  endif
  let text = substitute(text, '\<\%(wait\|disable\) fork\>', 'x', 'g')

  " Brackets: how many are open, and the text outside of them.
  let [closes, opens] = [0, 0]
  let outside = text
  if text =~# '[][(){}]'
    let [closes, opens] = s:CvPairs(text)
    while outside =~# '([^()]*)'
      let outside = substitute(outside, '([^()]*)', ' ', 'g')
    endwhile
    if stridx(outside, '(') >= 0
      let outside = strpart(outside, 0, stridx(outside, '('))
    endif
  endif
  let outside = trim(outside)

  " begin and end.
  let [begins, ends] = [0, 0]
  if text =~# '\<\%(begin\|end\)\>'
    for w in split(substitute(text, '\%(\<\%(begin\|end\)\>\)\@!\<\w\+\|\W', ' ', 'g'))
      if w ==# 'begin'
        let begins += 1
      elseif begins
        let begins -= 1
      else
        let ends += 1
      endif
    endfor
  endif

  let word = matchstr(text, '^\w\+')
  let c = text[0]
  let this = ends && word ==# 'end' ? 1 : word ==# 'endmodule' ? 2 : word =~# '^\%(end\w\+\|join\w*\)$' ? 1
    \ : word ==# 'begin' ? 3 : word ==# 'else' ? 6 : c ==# ')' || c ==# '}' ? 5 : c ==# ',' ? 8
    \ : c ==# '(' || c ==# '#' && text =~# '^#\s*\%((\|$\)' ? 9
    \ : stridx('*/%&|^<>=?:+-!', c) >= 0 && text !~# '^\%(++\|--\|->\|&\=[!~]\=\w\|![^=]\)' ? 7 : 0
  if c ==# '&' && this == 0
    " (A reduction needs no blank, a binary operator has one, mostly.)
    let this = 7
  endif

  let last = text[-1:]
  let tail = begins && text =~# '\<begin\%(\s*:\s*\w\+\)\=$' ? 5
    \ : last ==# '(' || last ==# '{' ? 4 : last ==# ',' ? 3
    \ : last ==# ';' ? 1
    \ : text =~# '\<\%(end\|join\)\w*\%(\s*:\s*\w\+\)\=$' ? 1
    \ : last ==# ':' ? (text =~# '=\|?\s\|\s?' ? 2 : 6)
    \ : stridx('*<>+-./%^&|!=?', last) >= 0 && text !~# '@\s*\*$' || text =~# '\<or$' ? 2 : 0
  if tail < 2
    " An open bracket goes on, whatever the line ends with.
    if begins
      let tail = 5
    elseif opens > 0
      let tail = text =~# '{[^{}]*$' && tail ? 4 : 2
    endif
  endif

  let start = 0
  if text =~# '^\%(extern\s\+\)\=\%(macro\)\=module\>'
    let start = text =~# '\<endmodule\>' ? 0 : 4
  elseif word ==# 'import' && text !~# '^import\s*"'
    let start = 5
  elseif text =~# s:cv_declares && text !~# '\<end\w\+' && text !~# '^virtual\s\+interface\>'
    let start = 3
  elseif outside =~# '^\%(\%(end\s\+\)\=else\s*\)\=\%(.*:\s*\)\=\%(\%(unique0\=\|priority\)\s\+\)\=\%(case[xz]\=\|randcase\)\s*\%(inside\)\=$'
    \ || outside =~# '\%(^\|[:;]\s*\)\%(fork\|generate\|specify\|table\)\%(\s*:\s*\w\+\)\=$'
    let start = 2
  elseif outside =~# s:cv_waits
    let start = 1
  elseif tail == 3 && !opens && !closes && (outside !~# '\w\s\+\w\|=\|^[.`}]' || outside =~# '^`\w\+\s*,$')
    let start = 6
  endif
  let extra = tail == 4 && (opens > 1 || text ==# '(' || last ==# '{' && text[-2:-2] !=# "'")
  let block = start == 2 ? get(s:cv_opens, matchstr(outside, '\<\%(case[xz]\=\|randcase\|fork\|generate\|specify\|table\)\>'), 0)
    \ : word ==# 'generate' ? 4 : 0
  let close = this == 1 ? get(s:cv_ends, word, 0) : ends ? 1 : 0

  " For s:cv_step: only what needs no look at a third line.
  let row = closes || close || extra || this > 6 && tail < 3 || start > 2 ? 9
    \ : tail > 1 ? tail : start ? 7 : !tail ? 0 : 1
  let col = !tail && c ==# '`' ? 9 : tail == 1 || tail == 5 || tail == 0 && start != 1 && start != 5 && !closes && this < 7 ? 0 : tail == 2 ? 1 : tail == 3 ? 2 : tail == 4 ? 4 : 3
  return [this, tail, start, closes, comment, close, 0, text =~# '`\@1<!\<if\>\%(.*`\@1<!\<else\>\)\@!', begins, block,
    \ comment || more ? 9 : row, more || comment ? 9 : col,
    \ comment || more ? 9 : this == 0 ? 0 : this == 1 && close <= 1 ? 1 : 9, extra]
endfunction

" Before the line v:lnum of a "gg=G": the next 1000 lines at once.
let s:cv_misses = 0
let s:cv_ahead = [0, 0]
let s:cv_tick = 0
function s:CvAhead()
  let s:cv_misses = 0
  let nr = bufnr('%')
  if s:cv_ahead[0] == nr && v:lnum <= s:cv_ahead[1] && v:lnum > s:cv_ahead[1] - 1000
    return
  endif
  if len(s:cv_raw) > 40000
    let s:cv_raw = {}
    let s:cv_lines = {}
  endif
  let s:cv_ahead = [nr, min([v:lnum + 1000, line('$')])]
  let lines = getline(v:lnum, s:cv_ahead[1])
  if match(lines, "\n") >= 0
    return
  endif
  let text = substitute("\n" . join(lines, "\n"), '\n\zs[ \t]\+', '', 'g')[1:]
  let lines = split(text, "\n", 1)
  let i = 0
  for line in split(s:CvAlike(text), "\n", 1)
    let s:cv_raw[lines[i]] = has_key(s:cv_lines, line) ? s:cv_lines[line] : s:CvJudge(line)
    let i += 1
  endfor
endfunction

" Levels to add for a line after a line (row, [10]) that follows another
" (column, [11]); 99: s:CvIndent() knows.
"         nothing  operator  ,  header, label  ( {
let s:cv_step = [
  \ [0, 99, 99, 99, 0],
  \ [0, 99, 99, 99, 0],
  \ [1, 0, 1, 1, 0],
  \ [1, 0, 0, 1, 0],
  \ [1, 0, 0, 1, 0],
  \ [1, 99, 1, 1, 1],
  \ [1, 99, 1, 1, 1],
  \ [1, 99, 1, 1, 1]]

" ---------------------------------------------------------------------------
" Walking up.

" The last line of code at or above lnum: no blank line, comment, `ifdef,
" `define or attribute.
function s:CvPrevCode(lnum)
  let l = prevnonblank(a:lnum)
  let stop = max([s:cv_top, a:lnum - 500])
  while l > stop
    if l > 1 && getline(l - 1)[-1:] ==# '\'
      " The end of something over several lines: a `define is no code at all.
      let from = l - 1
      while from > 1 && getline(from - 1)[-1:] ==# '\'
        let from -= 1
      endwhile
      if from > s:cv_top && s:CvLine(getline(from))[6]
        let l = prevnonblank(from - 1)
        continue
      endif
    endif
    let c = s:CvLine(getline(l))
    if (c[4] == 2 || c[4] == 3) && c[6]
      let l = s:CvCommentStart(l)
      let c = s:CvLine(getline(l))
    endif
    if !c[6]
      return l
    endif
    let l = prevnonblank((c[5] == 7 && c[9] == 7 ? s:CvBranches(l) : l) - 1)
  endwhile
  return 0
endfunction

" The `ifdef of the `else or `elsif in line l: what comes after such a line goes
" on from where the `ifdef began, and after the `endif only the last branch
" counts.  l itself when it is far away.
function s:CvBranches(l)
  let open = s:CvOpenBlock(a:l, 7)
  return open ? open : a:l
endfunction

" The line that opens the comment that ends in line lnum.
function s:CvCommentStart(lnum)
  let l = a:lnum - 1
  let stop = max([1, a:lnum - 1000])
  while l >= stop
    if stridx(getline(l), '/*') >= 0
      return s:CvLine(getline(l))[4] == 1 ? l : a:lnum
    endif
    let l -= 1
  endwhile
  return a:lnum
endfunction

" In a "gg=G" the lines above are what they will be, so what the functions below
" find is kept until it is over, by line: the line of code above it, the first
" line of its statement, the one that opens the block it closes and the one its
" statement belongs below.
let [s:cv_above, s:cv_heads, s:cv_open, s:cv_outer] = [{}, {}, {}, {}]

" The code line before line l, which has code.
function s:CvAbove(l)
  if has_key(s:cv_above, a:l)
    return s:cv_above[a:l]
  endif
  return s:CvPrevCode((s:CvLine(getline(a:l))[4] == 3 ? s:CvCommentStart(a:l) : a:l) - 1)
endfunction

" Not (at first sight) a line that closes what it opens.
let s:cv_unbalanced = '\%#=1^\s*`els\|^\%(\%([^][(){}"/*]\|([^][(){}"/*]*)\|\[[^][(){}"/*]*\]\)*\%(//.*\)\=$\)\@!'

" The line above lnum with the opening bracket of its closes-th closing one, or 0.
function s:CvOpenBracket(lnum, closes)
  let depth = a:closes
  let stop = max([1, a:lnum - 10000])
  let to = a:lnum - 1
  while to >= stop
    let from = max([stop, to - 63])
    let lines = reverse(getline(from, to))
    let i = match(lines, s:cv_unbalanced)
    while i >= 0
      let c = s:CvLine(lines[i])
      if c[5] == 7
        let from = s:CvBranches(to - i)
        break
      endif
      let [c, o] = s:CvBrackets(lines[i], to - i)
      if o >= depth
        return to - i
      endif
      let depth += c - o
      let i = match(lines, s:cv_unbalanced, i + 1)
    endwhile
    let to = from - 1
  endwhile
  return 0
endfunction

let s:cv_brackets = {}
function s:CvBrackets(line, lnum)
  if has_key(s:cv_brackets, a:line)
    return s:cv_brackets[a:line]
  endif
  let text = a:line
  let c = s:CvLine(text)
  if c[6]
    return [0, 0]
  endif
  if text =~# '["/*]'
    let text = substitute(text, '"\%(\\.\|[^"\\]\)*"\|//.*$\|/\*.\{-}\*/\|(\*\s*[^ )*].\{-}\*)', '', 'g')
    if c[4] > 1
      let text = text[strridx(text, '*/') + 2 :]
    endif
    if c[4] == 1
      let text = strpart(text, 0, stridx(text, '/*'))
    endif
  endif
  if len(s:cv_brackets) > 20000
    let s:cv_brackets = {}
  endif
  let s:cv_brackets[a:line] = s:CvPairs(text)
  return s:cv_brackets[a:line]
endfunction

let s:cv_blocks = map(['begin\|end', '\%(end\|rand\)\=case\|case[xz]', 'fork\|join\w*', '\%(end\)\=generate',
  \ '\%(end\)\=specify', '\%(end\)\=table'], '"\\C\\<\\%(" . v:val . "\\|\\%(^\\s*`\\)\\@<=els\\%(e\\|if\\)\\)\\>"')
call insert(s:cv_blocks, '')
call add(s:cv_blocks, '\C^\s*`\%(ifn\=def\|endif\)\>')

" The line above lnum that opens the block (kind) that ends in line lnum, or 0.
function s:CvOpenBlock(lnum, kind)
  if !has_key(s:cv_open, a:lnum)
    let s:cv_open[a:lnum] = s:CvFindBlock(a:lnum, a:kind)
  endif
  return s:cv_open[a:lnum]
endfunction

function s:CvFindBlock(lnum, kind)
  let depth = a:kind == 1 ? s:CvEnds(getline(a:lnum)) : 1
  let stop = max([1, a:lnum - 10000])
  let to = a:lnum - 1
  while to >= stop
    let from = max([stop, to - 63])
    let lines = reverse(getline(from, to))
    let i = match(lines, s:cv_blocks[a:kind])
    while i >= 0
      let c = s:CvLine(lines[i])
      if c[5] == 7 && a:kind < 7
        let from = s:CvBranches(to - i)
        break
      elseif a:kind == 1
        if c[8] >= depth
          return to - i
        endif
        let depth += (c[5] == 1 ? s:CvEnds(lines[i]) : 0) - c[8]
      elseif c[9] == a:kind
        let depth -= 1
        if !depth
          return to - i
        endif
      elseif c[5] == a:kind
        let depth += 1
      endif
      let i = match(lines, s:cv_blocks[a:kind], i + 1)
    endwhile
    let to = from - 1
  endwhile
  return 0
endfunction

" How many blocks of earlier lines the "end"s of a line close.
function s:CvEnds(line)
  if a:line =~# '^\s*end\>\%(.*\<end\>\)\@!'
    return 1
  endif
  let [n, open] = [0, 0]
  for w in split(substitute(substitute(a:line, '//.*', '', ''), '\%(\<\%(begin\|end\)\>\)\@!\<\w\+\|\W', ' ', 'g'))
    let open += w ==# 'begin' ? 1 : open ? -1 : 0
    let n += w ==# 'end' && !open ? 1 : 0
  endfor
  return max([n, 1])
endfunction

" The first line of the header or statement that line l is the last one of.
function s:CvHead(l)
  let l = a:l
  let from = []
  while !has_key(s:cv_heads, l)
    call add(from, l)
    let c = s:CvLine(getline(l))
    if c[3]
      let open = s:CvOpenBracket(l, c[3])
      if !open
        break
      endif
      let l = open
      continue
    endif
    let p = s:CvAbove(l)
    if !p
      break
    endif
    let t = s:CvLine(getline(p))
    if t[1] == 2 || t[1] == 3 || c[0] == 7 && !t[1] && t[2] != 1 || c[0] == 8 && !t[1]
      let l = p
    elseif c[0] == 9 && t[2] == 5
      let h = s:CvImporter(p)
      let l = h ? h : l
      break
    elseif c[0] == 9 && (!t[1] && (!t[2] || t[2] > 2) || t[2] > 2 && getline(p) =~# '\<import\>')
      let l = p
    else
      break
    endif
  endwhile
  let l = get(s:cv_heads, l, l)
  for i in from
    let s:cv_heads[i] = l
  endfor
  return l
endfunction

" The module or interface whose header goes on with the "import ...;" in line l, or 0.
function s:CvImporter(l)
  let p = a:l
  while p && s:CvLine(getline(p))[2] == 5
    let p = s:CvAbove(p)
  endwhile
  let t = p ? s:CvLine(getline(p)) : [0, 1, 0]
  return t[2] > 2 && t[2] < 5 && !t[1] ? p : 0
endfunction

" The line that the statement whose first line is l belongs below: the "if",
" "always" or label without a "begin" that it is the body of, and so on up.
" With else: the line with the "if" for an "else" after that statement.
function s:CvOuter(l, else)
  if a:else
    return s:CvFindOuter(a:l, 1)
  elseif !has_key(s:cv_outer, a:l)
    let s:cv_outer[a:l] = s:CvFindOuter(a:l, 0)
  endif
  return s:cv_outer[a:l]
endfunction

function s:CvFindOuter(l, else)
  let l = a:l
  let used = 0  " the "if" of the line has its "else"
  while 1
    if !a:else && l != a:l && has_key(s:cv_outer, l)
      return s:cv_outer[l]
    endif
    let c = s:CvLine(getline(l))
    if c[7]
      if a:else && !used
        return l
      endif
      let used = 0
    endif
    if c[0] == 6
      let p = s:CvAbove(l)
      if !p
        return l
      endif
      let l = s:CvOuter(s:CvHead(p), 1)
      let used = 1
      continue
    elseif c[5]
      let open = s:CvOpenBlock(l, c[5])
      let head = open ? s:CvHead(open) : 0
      if !head || s:CvWidth(head) != s:CvWidth(l) && s:CvWidth(open) != s:CvWidth(l)
        return l  " (one "end" for two "begin"s between `ifdefs)
      endif
      let used = getline(l) =~# '\C^\s*end\s*else\>'
      let l = head
      continue
    endif
    let p = c[0] == 1 || c[0] == 2 ? 0 : s:CvAbove(l)
    if !p
      return l
    endif
    let t = s:CvLine(getline(p))
    let head = !t[1] || t[1] == 6 ? s:CvHead(p) : 0
    if !head || !t[1] && s:CvLine(getline(head))[2] != 1
      return l
    endif
    let l = head
  endwhile
endfunction

" What is typed may read "end", "begin", "else" or "join" first and turn out to be a name
" (end_addr, begin_ptr, join_t).  Such lines, by number: the indent that this
" gave them, the one they have as a name and the word.  Nothing can change here
" while Vim asks for an indent; the line is put right when Vim is done with the
" keys it has, and until then s:CvWidth() tells the lines after it.
let s:cv_typed = {}
let s:cv_typed_buf = 0
let s:cv_ends_known = ' ' . join(filter(keys(s:cv_known), 'v:val =~# "^\\%(end\\|join\\)" && v:val !~# "^end_"')) . ' '

function s:CvWidth(l)
  return empty(s:cv_typed) || !s:CvIsName(a:l) ? indent(a:l) : s:cv_typed[a:l][1]
endfunction

" Whether line l is one of these and reads as a name now.
function s:CvIsName(l)
  let typed = get(s:cv_typed, a:l, [])
  if empty(typed) || bufnr('%') != s:cv_typed_buf || indent(a:l) != typed[0]
    return 0
  endif
  if typed[2] ==# ')'
    return getline(a:l) =~# '^\s*[^[:blank:])}]'
  endif
  let word = matchstr(getline(a:l), '^\s*\zs[[:alnum:]_$]\+')
  return len(word) > len(typed[2]) && stridx(word, typed[2]) == 0 && !has_key(s:cv_known, word)
endfunction

" So does what is typed in front of the ")" that <CR> took along: "#(<CR>.A (1),".
function s:CvType(ind)
  let word = trim(getline(v:lnum))
  let word = word =~# '^[)}]' ? ')' : word
  let name = s:CvIndent(s:CvLine('x'))
  if bufnr('%') != s:cv_typed_buf
    let [s:cv_typed, s:cv_typed_buf] = [{}, bufnr('%')]
  endif
  if name == a:ind || name < 0
    if has_key(s:cv_typed, v:lnum)
      unlet s:cv_typed[v:lnum]
    endif
    return
  endif
  let s:cv_typed[v:lnum] = [a:ind, name, word]
  augroup cavim_indent_typed
    autocmd! * <buffer>
    autocmd TextChangedI <buffer> call s:CvTyped(0)
    autocmd InsertLeave <buffer> call s:CvTyped(1)
  augroup END
endfunction

function s:CvTyped(over)
  for l in bufnr('%') == s:cv_typed_buf ? map(sort(keys(s:cv_typed), 'N'), 'str2nr(v:val)') : []
    if s:CvIsName(l)
      let word = matchstr(getline(l), '\w\+')
      if !a:over && l == line('.') && (pumvisible() || stridx(s:cv_ends_known, ' ' . word) >= 0 && getline(l) =~# '^\s*\w\+$')
        continue  " (Maybe "endcase"; and a menu of completions knows its column.)
      endif
      let [had, col] = [len(matchstr(getline(l), '^\s*')), col('.')]
      let to = s:cv_typed[l][1]
      let blanks = &expandtab ? repeat(' ', to) : repeat("\t", to / &tabstop) . repeat(' ', to % &tabstop)
      call setline(l, blanks . strpart(getline(l), had))
      if l == line('.')
        call cursor(l, max([1, col + len(blanks) - had]))
      endif
    elseif !a:over && l == line('.') && getline(l) =~# '^\s*\%(\w*$\|[)}]\)'
      continue
    endif
    unlet s:cv_typed[l]
  endfor
  if a:over || empty(s:cv_typed)
    let s:cv_typed = {}
    autocmd! cavim_indent_typed * <buffer>
  endif
endfunction

" s:multiple_comment belongs to one indent run ("gg=G", or typing on) in one
" buffer.  It was never reset, so after one file with an unbalanced /* ... */
" line every later indent in any buffer returned the previous line's indent.
let s:multiple_comment = 0
let s:cv_last_buf = -1
let s:cv_last_lnum = -1
function s:CvNewRun()
  if bufnr('%') != s:cv_last_buf || v:lnum != nextnonblank(s:cv_last_lnum + 1)
    let s:multiple_comment = 0
  endif
endfunction

" Multiple-line comment count: whether the line keeps the previous one's indent.
" The line that opens the comment is indented like code (the lines inside
" follow it), and a comment that ends in the middle of a line ("*/ wire y;")
" ends too; before, everything after it in the file kept the previous indent.
function s:CvInComment(comment)
  if a:comment == 1
    let s:multiple_comment += 1
    return 0
  elseif a:comment == 2 || a:comment == 3 && s:multiple_comment > 0
    let s:multiple_comment = max([0, s:multiple_comment - 1])
    return 1
  endif
  return s:multiple_comment > 0
endfunction

function s:CvOffset()
  return get(b:, 'systemverilog_indent_width', shiftwidth())
endfunction

" The value counts (0 = module bodies in column 0), not only whether the
" variable exists; after/indent sets it from the project.
function s:CvModuleOffset()
  return get(b:, 'systemverilog_indent_modules', 0) ? s:CvOffset() : 0
endfunction

" Runs once per line of "gg=G", which counts as one change in b:changedtick, at
" its end.  So when that is the same and this is the next line, the answers for
" the lines before it are still there from the last calls:
"  s:cv_at               the last line of code before it
"  s:cv_last, s:cv_prev  what s:CvLine() says of that one and of the one before
let s:cv_next = 0
let s:cv_top = 0
let s:cv_new = [9, 0, 0, 0, 0, 0, 0, 0, 0, 0, 9, 9, 9, 0]
let [s:cv_at, s:cv_last, s:cv_prev] = [-1, s:cv_new, s:cv_new]
function SystemVerilogIndent()
  let this = get(s:cv_raw, trim(getline(v:lnum), " \t", 1), s:cv_new)
  if v:lnum == s:cv_next && b:changedtick == s:cv_tick && this[12] < 9 && bufnr('%') == s:cv_last_buf && !s:multiple_comment
    if this[12] == 4
      let [s:cv_last_lnum, s:cv_next] = [v:lnum, nextnonblank(v:lnum + 1)]
      return 0
    endif
    let step = s:cv_last[10] < 9 && s:cv_prev[11] < 9 ? s:cv_step[s:cv_last[10]][s:cv_prev[11]] : 99
    if step < 99
      let step -= this[12]
      let ind = indent(s:cv_at) + (step ? step * get(b:, 'systemverilog_indent_width', shiftwidth()) : 0)
      if !this[6]
        let s:cv_above[v:lnum] = s:cv_at
        let [s:cv_prev, s:cv_last, s:cv_at] = [s:cv_last, this, v:lnum]
      endif
      let [s:cv_last_lnum, s:cv_next] = [v:lnum, nextnonblank(v:lnum + 1)]
      return ind
    endif
  endif
  " The same for a line after the end of a statement: the last rule of s:CvIndent().
  if s:cv_last[1] == 1 && (this[12] < 2 || this[0] == 6 && !this[4]) && v:lnum == s:cv_next && b:changedtick == s:cv_tick
    \ && bufnr('%') == s:cv_last_buf && !s:multiple_comment
    let head = s:CvHead(s:cv_at)
    if s:CvLine(getline(head))[2] < 3
      let ind = s:CvWidth(s:CvOuter(head, this[0] == 6)) - (this[12] == 1 ? s:CvOffset() : 0)
      if !this[6]
        let s:cv_above[v:lnum] = s:cv_at
        let [s:cv_prev, s:cv_last, s:cv_at] = [s:cv_last, this, v:lnum]
      endif
      let [s:cv_last_lnum, s:cv_next] = [v:lnum, getline(v:lnum)[-1:] ==# '\' ? 0 : nextnonblank(v:lnum + 1)]
      return ind
    endif
  endif
  if s:multiple_comment
    call s:CvNewRun()
  endif
  let s:cv_last_buf = bufnr('%')
  let s:cv_last_lnum = v:lnum
  let s:cv_top = 0
  let this = s:CvLine(getline(v:lnum))
  if v:lnum != s:cv_next || b:changedtick != s:cv_tick
    let s:cv_at = -1
    let [s:cv_above, s:cv_heads, s:cv_open, s:cv_outer] = [{}, {}, {}, {}]
  endif
  let ind = s:CvIndent(this)
  if (this[0] >= 1 && this[0] <= 3 || this[0] == 6) && mode() =~# '^[iR]' && getline(v:lnum) =~# '^\s*\w\+$'
    \ || this[0] == 5 && mode() =~# '^[iR]' && v:lnum == line('.') && strpart(getline('.'), 0, col('.') - 1) =~# '^\s*$'
    call s:CvType(ind)
  endif
  let s:cv_next = 0
  if !s:multiple_comment && s:cv_at >= 0 && getline(v:lnum)[-1:] !=# '\'
    if !this[6]
      let s:cv_above[v:lnum] = s:cv_at
      let [s:cv_prev, s:cv_last, s:cv_at] = [s:cv_last, this, v:lnum]
    endif
    let s:cv_next = nextnonblank(v:lnum + 1)
  endif
  let s:cv_tick = b:changedtick
  return ind
endfunction

" The rules for a line (this: s:CvLine() of it):
" - Conditional directives and a `define over several lines go to column 0, the
"   lines of such a `define and of a comment stay as they are.
" - ")" and "}" line up with the line that opened it.
" - After an operator, a "," or a "(" the statement goes on: one level in, once.
" - After "if (...)", "begin", "case (...)", a label or the header of a function:
"   one level in; after that of a module as the project says.
" - After the end of a statement: back to where it began, or the "if" or label
"   it is the body of; an "else" to its "if".
" - "end" goes back a level, "begin" stays with its "if" or label.
function s:CvIndent(this)
  let this = a:this
  let above = prevnonblank(v:lnum - 1)
  let inside = (this[4] || s:multiple_comment) && s:CvInComment(this[4])
  if !above
    let s:cv_at = 0
    return 0
  endif
  if inside
    let s:cv_at = -1
    return indent(above)
  endif
  if getline(v:lnum - 1)[-1:] ==# '\' && v:lnum > 1
    let from = v:lnum - 1
    while from > 1 && getline(from - 1)[-1:] ==# '\'
      let from -= 1
    endwhile
    if s:CvLine(getline(from))[6]
      if mode() !~# '^[iR]'
        let s:cv_at = -1
        return -1
      endif
      let s:cv_top = from
    endif
  endif
  if this[4] != 1 && s:CvLine(getline(above))[4] == 1
    return indent(above)
  endif
  if s:cv_at < 0
    let s:cv_at = s:CvPrevCode(v:lnum - 1)
    let s:cv_last = s:cv_at ? s:CvLine(getline(s:cv_at)) : s:cv_new
    let p = s:cv_at ? s:CvAbove(s:cv_at) : 0
    let s:cv_prev = p ? s:CvLine(getline(p)) : s:cv_new
  endif
  if this[0] == 4 && this[5] == 7 && this[9] == 7 && s:cv_at
    let s:cv_at = s:CvPrevCode(s:CvBranches(v:lnum) - 1)
    let s:cv_last = s:cv_at ? s:CvLine(getline(s:cv_at)) : s:cv_new
    let p = s:cv_at ? s:CvAbove(s:cv_at) : 0
    let s:cv_prev = p ? s:CvLine(getline(p)) : s:cv_new
  endif
  if this[0] == 4 || !s:cv_at
    return 0
  endif
  let [l, last] = [s:cv_at, s:cv_last]
  let kind = this[0]
  if kind == 5
    let open = s:CvOpenBracket(v:lnum, 1)
    if open
      return s:CvWidth(open)
    endif
    let kind = 0
  elseif this[5] > 1
    let open = s:CvOpenBlock(v:lnum, this[5])
    if open
      return s:CvWidth(s:CvHead(open))
    endif
  endif
  let off = s:CvOffset()

  if last[1] == 2 || last[1] == 3
    let item = last[1] == 3 ? s:CvItem(l) : l
    let before = s:CvBefore(item)
    let ind = s:CvWidth(item) + (before == 3 && last[1] == 2
      \ || (before < 2 || before > 4) && s:CvLine(getline(item))[2] != 6 ? off : 0)
    return kind == 1 ? ind - off : ind
  elseif last[1] == 4
    let before = s:CvBefore(l)
    return s:CvWidth(l) + (before > 1 && before < 5 && !last[13] ? 0 : off)
  endif

  let head = s:CvHead(l)
  let ind = s:CvWidth(head)
  if last[1] == 5
    return ind + (kind == 1 ? 0 : off)
  elseif last[1] == 6
    return ind + (kind == 3 ? 0 : off)
  endif
  let start = s:CvLine(getline(head))[2]
  if !last[1] && start == 1
    return ind + (kind == 3 ? 0 : off)
  elseif !last[1] && start == 2
    let ind += off
  elseif kind == 9 && start > 2 && (!last[1] || start == 5 || getline(head) =~# '\<import\>')
    let h = start == 5 ? s:CvImporter(head) : head
    return s:CvWidth(h ? h : head)
  elseif start == 3 || start == 4 && !last[1]
    let ind += off
  elseif start == 4
    let ind += s:CvModuleOffset()
  elseif !last[1] && kind == 8
    let p = s:CvAbove(head)
    return s:CvWidth(l == head || last[0] == 8 ? l : head) + (last[0] == 8 || p && s:CvLine(getline(p))[1] == 4 ? 0 : off)
  elseif !last[1] && kind == 7
    " Level with the line before, or with the one that opens what that closes.
    let open = last[3] ? s:CvOpenBracket(l, last[3]) : 0
    let [l, last] = open ? [open, s:CvLine(getline(open))] : [l, last]
    let p = s:CvAbove(l)
    let p = p ? s:CvLine(getline(p))[1] : 0
    return l != head && (last[0] == 7 || p == 2 || p == 4) ? s:CvWidth(l) : ind + off
  elseif !last[1] && kind == 9
    return ind
  else
    let ind = s:CvWidth(s:CvOuter(head, kind == 6))
  endif
  return kind == 1 ? ind - off : kind == 2 ? ind - s:CvModuleOffset() : ind
endfunction

" How the line above line l ends; a macro that is an item of a list has no comma.
function s:CvBefore(l)
  let p = s:CvAbove(a:l)
  while p && getline(p) =~# '^\s*`' && !s:CvLine(getline(p))[1]
    let p = s:CvAbove(p)
  endwhile
  return p ? s:CvLine(getline(p))[1] : 0
endfunction

" The first line of the list item that ends in line l.
function s:CvItem(l)
  let l = a:l
  while 1
    let c = s:CvLine(getline(l))
    let open = c[3] ? s:CvOpenBracket(l, c[3]) : 0
    if open
      let l = open
      continue
    endif
    let p = s:CvAbove(l)
    if !p || s:CvLine(getline(p))[1] != 2
      return l
    endif
    let l = p
  endwhile
endfunction

let &cpo = s:cpo_save
unlet s:cpo_save

" vim:sw=2

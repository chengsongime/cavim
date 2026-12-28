" :LintNew says which one is new when several findings of a file have the same
" text: an edit moves the others.
execute 'source' fnameescape(expand('<sfile>:p:h') . '/lib.vim')
let s:base = {'filename': 'a.sv', 'class': '[style]', 'text': 'trailing whitespace', 'type': 'I'}
let s:Items = {places -> map(copy(places), 'extend({"lnum": v:val[0], "col": v:val[1], "text": len(v:val) > 2 ? v:val[2] : s:base.text}, s:base, "keep")')}
let s:Lines = {items -> map(copy(items), 'v:val.lnum')}
function! s:compare(old, new) abort
  let l:d = cavim#lintdelta#compare(s:Items(a:old), s:Items(a:new))
  return [s:Lines(l:d.new), s:Lines(l:d.existing), s:Lines(l:d.resolved)]
endfunction

" Added above older ones, a line with one of its own.
call TEqual(s:compare([[5, 9], [6, 9], [8, 9]], [[4, 9], [6, 9], [7, 9], [9, 9]]), [[4], [6, 7, 9], []], 'new above the others')
call TEqual(s:compare([[4, 9], [6, 9], [7, 9], [9, 9]], [[5, 9], [6, 9], [8, 9]]), [[], [5, 6, 8], [4]], 'and removed again')
call TEqual(s:compare([[100, 5]], [[20, 5], [103, 5]]), [[20], [103], []], 'the nearest when nothing else tells')
call TEqual(s:compare([[100, 5]], [[100, 5], [103, 5]]), [[103], [100], []], 'the same place before any other')
call TEqual(s:compare([[3, 5], [9, 1, 'gone'], [10, 5]], [[3, 5], [9, 1, 'other'], [11, 5]]), [[9], [3, 11], [9]], 'texts that only one side has')
call TEqual(s:compare([], [[3, 5]]), [[3], [], []], 'none before')
call TEqual(s:compare([[3, 5]], []), [[], [], [3]], 'none now')

" Edits of a file of 400 lines, of which most have a finding or two of three
" texts: what is said against what was done.
let s:rand = srand(7)
let [s:rounds, s:wrong] = [60, 0]
for s:round in range(s:rounds)
  let s:id = 0
  let s:file = []  " of each line: [[col, text, number]...]
  let s:Line = {-> map(range([0, 0, 1, 1, 2][rand(s:rand) % 5]), '[1 + v:key * 40 + rand(s:rand) % 30, "text" . (rand(s:rand) % 3), 0]')}
  for s:i in range(400)
    let s:line = s:Line()
    for s:f in s:line
      let s:id += 1
      let s:f[2] = s:id
    endfor
    call add(s:file, s:line)
  endfor
  let s:Rows = {file -> flattennew(map(copy(file), {n, line -> map(copy(line), '[n + 1, v:val[0], v:val[1], v:val[2]]')}), 1)}
  let s:before = s:Rows(s:file)
  " One to three places, some lines added and some deleted at each.
  for s:e in range(1 + rand(s:rand) % 3)
    let s:at = rand(s:rand) % 380
    let s:deleted = rand(s:rand) % 4
    if s:deleted
      call remove(s:file, s:at, s:at + s:deleted - 1)
    endif
    call extend(s:file, map(range(rand(s:rand) % 6), 's:Line()'), s:at)
  endfor
  let s:now = s:Rows(s:file)
  let s:d = cavim#lintdelta#compare(s:Items(s:before), s:Items(s:now))
  " Each kind has as few new and resolved ones as its numbers allow.
  for s:kind in ['text0', 'text1', 'text2']
    let s:n = map([s:before, s:now, s:d.new, s:d.existing, s:d.resolved],
          \ {_, rows -> len(filter(copy(rows), {_, r -> (type(r) == v:t_dict ? r.text : r[2]) ==# s:kind}))})
    call TEqual([s:n[2] + s:n[3], s:n[4] + s:n[3], min([s:n[2], s:n[4]])], [s:n[1], s:n[0], 0], 'numbers of ' . s:kind)
  endfor
  let s:known = {}
  for s:r in s:now
    let s:known[s:r[0] . ' ' . s:r[1] . ' ' . s:r[2]] = s:r[3]
  endfor
  let s:wrong += len(filter(copy(s:d.new), 's:known[v:val.lnum . " " . v:val.col . " " . v:val.text]'))
endfor
" A line that was edited has one that is new and one that is resolved: these are
" the same finding here.  Beside them no old one is called new.
call TNote(printf('old ones called new: %d in %d edits of files', s:wrong, s:rounds))
call TTrue(s:wrong <= s:rounds / 10, 'the new ones are those of the edit: ' . s:wrong)
call TDone('test_lint_moved')

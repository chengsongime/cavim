" :cvseq start end [step] (REVIEW RTL-J): the current line, or the lines of
" a range, is a template copied once per number, its placeholders replaced:
"   {i}      the number
"   {i:0N}   the number zero-padded to at least N digits, e.g. {i:02} -> 07
" The numbers run from start towards end by step (default 1 or -1); end is
" included when a step lands on it.  Nothing changes when there is no
" placeholder, the step is 0 or points away from end; one u undoes it all.

if exists('g:autoloaded_cavim_seq')
  finish
endif
let g:autoloaded_cavim_seq = 1

let s:placeholder = '\C{i\%(:0\(\d\+\)\)\=}'

" The numbers, or a string saying why not.
function! cavim#seq#numbers(start, end, ...) abort
  let l:step = a:0 && a:1 isnot v:null ? a:1 : (a:end >= a:start ? 1 : -1)
  if l:step == 0
    return 'step must not be 0'
  endif
  if (a:end - a:start) * l:step < 0
    return printf('step %d does not go from %d to %d', l:step, a:start, a:end)
  endif
  let l:out = []
  let l:i = a:start
  while (l:step > 0 && l:i <= a:end) || (l:step < 0 && l:i >= a:end)
    call add(l:out, l:i)
    if len(l:out) > 100000
      return 'more than 100000 copies'
    endif
    let l:i += l:step
  endwhile
  return l:out
endfunction

" Template lines expanded for each number.
function! cavim#seq#expand(lines, numbers) abort
  let l:out = []
  for l:n in a:numbers
    for l:line in a:lines
      call add(l:out, substitute(l:line, s:placeholder,
            \ '\=submatch(1) ==# "" ? string(l:n) : printf("%0*d", str2nr(submatch(1)), l:n)', 'g'))
    endfor
  endfor
  return l:out
endfunction

function! cavim#seq#command(line1, line2, args) abort
  let l:argv = split(a:args)
  if len(l:argv) < 2 || len(l:argv) > 3 || !empty(filter(copy(l:argv), 'v:val !~# "^-\\=\\d\\+$"'))
    call cavim#ui#error('Usage: :cvseq start end [step]  (template: the line or range, with {i} or {i:02})')
    return
  endif
  let l:lines = getline(a:line1, a:line2)
  if empty(filter(copy(l:lines), 'v:val =~# s:placeholder'))
    call cavim#ui#error('cvseq: no {i} or {i:0N} placeholder in the template; nothing changed')
    return
  endif
  let l:nums = cavim#seq#numbers(str2nr(l:argv[0]), str2nr(l:argv[1]),
        \ len(l:argv) > 2 ? str2nr(l:argv[2]) : v:null)
  if type(l:nums) == v:t_string
    call cavim#ui#error('cvseq: ' . l:nums . '; nothing changed')
    return
  endif
  let l:new = cavim#seq#expand(l:lines, l:nums)
  " One change for undo: replace the template lines in place.
  call setline(a:line1, l:new[: a:line2 - a:line1])
  if len(l:new) > a:line2 - a:line1 + 1
    call append(a:line2, l:new[a:line2 - a:line1 + 1 :])
  endif
  call cavim#ui#echo(printf('cvseq: %d copies (%s)', len(l:nums),
        \ len(l:nums) > 3 ? l:nums[0] . ', ' . l:nums[1] . ' ... ' . l:nums[-1] : join(l:nums, ', ')), 'None')
endfunction

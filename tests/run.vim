" Runs the test $CV_TEST_FILE inside :try, so that an error nobody catches fails
" it.  Without this Vim goes on after the line with the error, and the assertion
" in that line is gone: the test passes with one less.
" (Vim runs this file before VimEnter; the earlier command names are defined then.)
doautocmd <nomodeline> cavim VimEnter
try
  execute 'source' fnameescape($CV_TEST_FILE)
catch
  let s:why = 'stopped at an error: ' . v:exception . ' in ' . v:throwpoint
  if !exists('*TDone')
    call writefile([s:why], $CAVIM_TEST_RESULT)
    cquit 1
  endif
  call add(g:t_fail, 'FAIL: ' . s:why)
  call TDone(fnamemodify($CV_TEST_FILE, ':t:r'))
endtry

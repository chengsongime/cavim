" A tool that has exited before Vim looks at it the first time did run: that
" is not 'failed to start', which drops its output and its exit status.
execute 'source' fnameescape(expand('<sfile>:p:h') . '/lib.vim')

let s:job = job_start(['false'])
call TEqual(cavim#eda#not_started(s:job), 0, 'started')
for s:i in range(200)
  if job_status(s:job) ==# 'dead'
    break
  endif
  sleep 50m
endfor
call TEqual(job_status(s:job), 'dead', 'and through')
call TEqual(cavim#eda#not_started(s:job), 0, 'a job that is through did start')

call TDone('test_eda_fast_exit')

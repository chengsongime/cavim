Written by hand for `test_eda_tops`: the form is that of the logs in `testdata/eda_logs*`,
the messages are those of a design with a library module in its filelist and of one with a
syntax error.

- `vcs_no_top.log`   — `vcs -F sim.f` without `-top`: a library module that nothing instantiates
  is elaborated with its default parameters
- `spyglass_stopped.stdout` — the end of SpyGlass's output after a syntax error (exit 6); its
  report is `testdata/eda_logs_failures/syntax.rpt`

Samples for the tests, for the design in `testdata/eda_probe`. They are not logs of a tool: the
messages have the codes and the form that VCS and SpyGlass give them, because the parsers know
them by these; the head, user, directories and dates are made up. The parsers in `autoload/cavim/eda.vim` are tested against these files. For a new case
write a file in the same form; do not commit a log or a report as a tool wrote it.

- `vcs_lint.log`   — `vcs +lint=all`, undeclared identifier removed: Lint-[UI], [ONGS], [WMIA-L]
- `vcs_error.log`  — `eda_probe` as is: Error-[IND] with `file, line`
- `vcs_syntax.log` — missing `;`: Error-[SE] with `"file", line:` in the text
- `moresimple.rpt` — `spyglass -batch ... -goals lint/lint_rtl`

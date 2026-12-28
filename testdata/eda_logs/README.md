Shortened stand-ins for the output of VCS T-2022.06 and SpyGlass T-2022.06-1 on the design in
`testdata/eda_probe`. The messages have the text and form that these tools give them. The notice
of the vendor, the link commands and the list of policies are left out; user and directories are
made up. The parsers in `autoload/cavim/eda.vim` are tested against these files. For a new case
write a file in the same form; do not commit a log or a report as a tool wrote it.

- `vcs_lint.log`   — `vcs +lint=all`, undeclared identifier removed: Lint-[UI], [ONGS], [WMIA-L]
- `vcs_error.log`  — `eda_probe` as is: Error-[IND] with `file, line`
- `vcs_syntax.log` — missing `;`: Error-[SE] with `"file", line:` in the text
- `moresimple.rpt` — `spyglass -batch ... -goals lint/lint_rtl`

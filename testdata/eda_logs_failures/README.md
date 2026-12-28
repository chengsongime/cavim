Shortened stand-ins for VCS T-2022.06 and SpyGlass T-2022.06-1 output, for runs that fail or
have more messages than `testdata/eda_logs`. Shortened in the same way as those; do not commit
a log or a report that a tool wrote.

- `hex_ids.rpt`     — a design with 2000 instances: message IDs are hexadecimal (`[7D7]`)
- `syntax.rpt`      — SpyGlass could not read the design (exit 6): FATAL MESSAGES, severity Syntax
- `vcs_urmi.log`    — missing modules: parameters, instance array, escaped names, generate loop
- `vcs_c_model.log` — `vcs ... model.c` with a C syntax error (exit 2): no `Error-[...]` line

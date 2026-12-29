# VCS messages, one kind in each file

Samples for
`vcs -full64 -sverilog +lint=all -top <t>_top <t>_top.sv leaf.sv -l vcs_<t>.log`
for the files in `src`. Made in the same way as `testdata/eda_logs`; do not commit a log
that a tool wrote.

| log | messages |
|---|---|
| `vcs_lint.log` | Lint-[TFIPC-L], [UI] x2, [ONGS], [WMIA-L], [PCWM-L] |
| `vcs_ind.log` | Error-[IND] |
| `vcs_syn.log` | Error-[SE] (no "file, line" line) |
| `vcs_urmi.log` | Error-[CFCILFBI] (unknown module) |
| `vcs_drv.log` | Error-[ICPSD] (assign and always_ff on one variable) |
| `vcs_port.log` | Error-[UPIMI-E] (port not in the module) |

Used by `tests/test_eda_detail.vim` (shortened quickfix text).
Other versions of VCS may write other forms; the parser is lenient, but tested
with these only.

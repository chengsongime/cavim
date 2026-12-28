Shortened stand-ins for VCS T-2022.06 output, for runs whose log has no message at all.
Shortened in the same way as `testdata/eda_logs`; do not commit a log that a tool wrote.

- `no_license.log`, `no_license.stdout` — no license server (exit 255): only stdout says so
- `unchanged.log` — the same command a second time (exit 0): VCS does not compile, so it reports nothing

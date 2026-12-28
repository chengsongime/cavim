# New-file templates, expanded

What `templates/<kind>.<ext>` expands to for these file names, with author
`tester` and date `2026-12-19`, every field left at its default.
Written by an independent renderer, not by vim-vsnip; used by
`tests/test_templates.vim`, which also formats each one with the
`templates/lazyverilog.toml` settings and expects no change.

For our own server: package and interface
bodies are indented one level (`outmost_block_units = "module"`), and a
declaration's semicolon column is one space after the widest name.
`testdata/templates_expected` is the same set for the v2.3.2 release server.

| file | template | kind |
|---|---|---|
| chip_top.sv / chip_top.v | newfile.sv / newfile.v | rtl (default for new files) |
| soc_top.sv / soc_top.v | top.sv / top.v | top |
| tb_core.sv / core_tb.v | tb.sv / tb.v | tb (`TB_CORE`, DUT `CORE U_DUT`) |
| bus_pkg.sv | pkg.sv | pkg |
| axi_if.sv | if.sv | if |
| bus_defs.svh / bus_defs.vh | newfile.svh / newfile.vh | header |

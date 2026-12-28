# Test fixtures

Small designs, filelists and settings that the tests in `tests/` read. They were written for
these tests, except for the files named below. `eda_logs*` holds stand-ins for the output of VCS
and SpyGlass, see the README there.

## Files from LazyVerilog

LazyVerilog (https://github.com/lazyverilog/LazyVerilog) has these in `tests/fixtures/cli_smoke`.
MIT License, Copyright (c) 2025 LazyVerilog Contributors; the text is in `LICENSE` at the top of
this repository.

- `rtltree/`: `m_top.sv`, `m_leaf.sv` and `rtltree.f` as they are, `lazyverilog.toml` with a
  `[design]` section added
- `implicit/ip/m_leaf.sv`: `rtltree/m_leaf.sv` with other spacing
- `lint/m_top.sv`: from the file of the same name, body changed

## Names and lines taken from open designs

Some fixtures repeat a shape that caused a fault in an open design. These take over parameter
names, defaults or single macro lines; the bodies are our own:

| file | after | licence |
|---|---|---|
| `message_line/arb_tree.sv` (parameters, `data_i`) | `rr_arb_tree.sv` of PULP common_cells | Solderpad Hardware License 0.51 |
| `inst_style/lib.sv` (header of `sync`) | `sync.sv` of PULP common_cells | Solderpad Hardware License 0.51 |
| `generation_pkg/uart.sv` (first three parameters) | `uart.sv` of OpenTitan | Apache License 2.0 |
| `autogen_macros/defs.vh` (`CLOG2`, `UP`), `UNUSED_PIN` in `update_macro/top.sv` and `autoinst_reasons/top.sv` | `VX_platform.vh` of Vortex | Apache License 2.0 |
| `UP` in `format_layout2/layout.sv` and `layout.expected` | `VX_config.vh` of Vortex | Apache License 2.0 |
| `interface_nav/wb_if.sv` (signals and modports) | `VX_writeback_if.sv` of Vortex | Apache License 2.0 |

- PULP common_cells: Copyright ETH Zurich and University of Bologna. Licensed under the
  Solderpad Hardware License, Version 0.51, http://solderpad.org/licenses/SHL-0.51
- OpenTitan: Copyright lowRISC contributors (OpenTitan project). Licensed under the Apache
  License, Version 2.0, http://www.apache.org/licenses/LICENSE-2.0
- Vortex: Copyright © 2019-2023. Licensed under the Apache License, Version 2.0,
  http://www.apache.org/licenses/LICENSE-2.0

Unless required by applicable law or agreed to in writing, what is distributed under these
licences is distributed on an "AS IS" BASIS, WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND,
either express or implied.

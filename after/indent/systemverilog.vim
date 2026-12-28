" cavim: indent module bodies as the project's :cvformat does:
" [format] default_indent_level_inside_outmost_block of lazyverilog.toml,
" one level when unset (upstream's default).  A value the user set wins.
call cavim#toml#apply_indent()

prep_inst() { cat > rtl/chip_top.sv <<'V'
module CHIP_TOP(
    input  logic       clk,
    input  logic       rst_n,

    input  logic       wr_valid,
    input  logic [7:0] wr_data,
    input  logic       rd_ready
);



endmodule
V
}
scene_inst() { start rtl/chip_top.sv; do_ 'call cursor(10, 1)'; rec
  cmd 'cvinst FIFO'; sleep 2; cmd cvautowire; sleep 2.5; k y; stop 3; }
prep_connect() { sed -i 's/^    output logic                  rd_valid,/    output logic                  wr_full,\n&/; s/^assign wr_ready = .*/&\nassign wr_full = fifo_full;/' rtl/fifo.sv
  sed -i 's/^    input  logic \[DIV_WIDTH-1:0\] cfg_div,/&\n    input  logic                 cfg_hold,/' rtl/uart_tx.sv; }
scene_connect() { start rtl/chip_top.sv; do_ 'normal! 16Gzt'; rec
  D=35 cmd 'cvconnect CHIP_TOP.U_CORE.U_FIFO.wr_full CHIP_TOP.U_UART.cfg_hold'; sleep 4; k y; sleep 2; k Return; sleep .5; cmd '40'; k z t; stop 3; }
scene_tree() { start rtl/chip_top.sv; rec; cmd cvtreeelab; sleep 1.8; k ctrl+w l; k 6 G; sleep 1; k Return; stop 2.5; }
scene_cone() { start rtl/chip_top.sv; do_ 'call search("result_data")'; rec; cmd cvcone; sleep 2.5; k ctrl+w j; k j j j j; sleep 1; k Return; stop 2.5; }
scene_menu() { start rtl/chip_top.sv; rec; cmd cv; sleep 2.2; t tree; sleep 1.2; k Down; sleep .8; k Return; stop 2.5; }
prep_format() { python3 - <<'P'
import re
p='rtl/core.sv';s=open(p).read()
s=re.sub(r'(?<=\S) {2,}',' ',s); s=re.sub(r'^    (?=\.)','  ',s,flags=re.M); s=re.sub(r'^ {8,}',lambda m:' '*(len(m.group())//2-1),s,flags=re.M)
open(p,'w').write(s)
P
}
scene_format() { start rtl/core.sv; do_ 'normal! 20Gzt'; rec; sleep 1; cmd cvformat; stop 2.5; }
scene_update() { start rtl/fifo.sv; do_ 'call search("rd_data$")'; rec
  k A comma Return; t 'output logic                  rd_empty'; k Escape; sleep .8; cmd cvupdate; sleep 2.5; k 4; sleep 1.2; k 1; sleep 3
  k y; sleep 2; k Return; sleep .5; cmd 'e rtl/core.sv'; sleep .6; cmd '36'; stop 3; }
prep_lint() { sed -i 's/^logic \[7:0\] result ;/logic [3:0] result ;/; s/fifo_ready = !out_valid/fifo_ready = !out_vld/' rtl/core.sv; }
scene_lint() { start rtl/core.sv; rec; cmd cvlint; sleep 2; k ctrl+w j; k j; sleep .8; k Return; stop 2.5; }

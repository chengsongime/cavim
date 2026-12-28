" The testbench of a module with type parameters and a config parameter of a package
" type compiles as :cvnew writes it: `parameter type`, the types of an instance in the
" project when they have a name, signals of these types, the config by its name.
execute 'source' fnameescape(expand('<sfile>:p:h') . '/lib.vim')
set nomore hidden
let s:dir = TCopyFixture('cvnew_tb_types')
execute 'cd' fnameescape(s:dir)

function! s:block(from, to) abort
  let l:a = match(getline(1, '$'), a:from)
  return l:a < 0 ? [] : getline(l:a + 1, match(getline(1, '$'), a:to, l:a) + 1)
endfunction
function! s:tb(name) abort
  execute 'edit' a:name
  call feedkeys("\<Esc>", 'xt')
  call vsnip#deactivate()
endfunction
" What the compiler says about the testbench.
function! s:lint() abort
  silent write
  CvProjectAdd
  silent CvLint
  return map(getqflist(), 'v:val.lnum . ": " . v:val.text')
endfunction

edit soc.sv
call TTrue(TWaitForServer(), 'server runs')
for s:i in range(100)
  if len(cavim#inst#modules()) >= 5 | break | endif
  sleep 100m
endfor

" ---- types of a package, from the instance in SOC ----
call s:tb('tb_periph.sv')
call TEqual(s:block('^parameter DLY', '^$'), ['parameter DLY = 0.1;',
      \ 'parameter CFG        = cfg_pkg::DEFAULT_CFG; // U_PERIPH has SOC_CFG',
      \ 'parameter type req_t = soc_pkg::req_t;',
      \ 'parameter type rsp_t = soc_pkg::rsp_t;',
      \ 'parameter NUM        = 2;', ''], 'parameters')
call TEqual(s:block('^// DUT signals', '^$')[2:], [
      \ 'req_t           req_i     ;',
      \ 'rsp_t           rsp_o     ;',
      \ 'rsp_t [NUM-1:0] sub_rsp_i ;',
      \ 'logic [NUM-1:0] irq_o     ;', ''], 'signals')
call TMatch(join(getline(1, '$'), "\n"), "    req_i = req_t'(0);\n    sub_rsp_i = '0;\n", 'start values')
call TEqual(s:block('^PERIPH #(', '^)'), ['PERIPH #(', '    .CFG   (CFG  ),', '    .req_t (req_t),', '    .rsp_t (rsp_t),',
      \ '    .NUM   (NUM  )', ') U_DUT ('], 'instance')
call TEqual(s:lint(), [], 'it compiles')

" ---- a default that says enough, and one whose instance has a type without a name ----
call s:tb('tb_fifo.sv')
call TEqual(s:block('^parameter WIDTH', '^$'), ['parameter WIDTH       = 8;', 'parameter type data_t = logic [WIDTH-1:0];', ''], 'the default of the module')
call TEqual(s:block('^// DUT signals', '^$')[2:], ['data_t data_i ;', 'data_t data_o ;', ''], 'its signals')
call TEqual(s:lint(), [], 'it compiles')
call s:tb('tb_cut.sv')
call TEqual(s:block('^parameter type', '^$'), ['parameter type T = logic; // TODO: the type', ''], 'pair_t is a type of SOC only')
call TEqual(s:block('^logic', '^$'), ['logic  clk   ;', 'logic  rst_n ;', ''], 'a DUT without a clock: the clock of the template')
call TEqual(s:lint(), [], 'it compiles')

" ---- enum parameters stay with the DUT ----
call s:tb('tb_mode.sv')
call TEqual(s:block('^parameter DLY', '^$'), ['parameter DLY = 0.1;', 'parameter W = 4;', ''], 'no enum as bits')
call TEqual(s:block('^// DUT signals', '^$')[2:], ['logic           [W-1:0] a_i    ;', 'cfg_pkg::mode_e         mode_o ;', ''], 'signals')
call TEqual(s:lint(), [], 'it compiles')

" ---- Verilog has no type parameters ----
call s:tb('tb_fifo.v')
call TEqual(s:block('^parameter WIDTH', '^$'), ['parameter WIDTH = 8;', ''], 'Verilog: only the width')
call TEqual(s:block('^// DUT signals', '^$')[2:], ['reg  [7:0] data_i ;', 'wire [7:0] data_o ;', ''], 'Verilog: signals')
silent write
call TDone('test_cvnew_tb_types')

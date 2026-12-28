" What synthesis leaves out (translate_off to translate_on) gets no new wires,
" ports or connections: they would be missing in the netlist only.
execute 'source' fnameescape(expand('<sfile>:p:h') . '/lib.vim')
set nomore hidden noswapfile
let s:dir = TCopyFixture('synth_regions')
execute 'edit' fnameescape(s:dir . '/top.sv')
call TTrue(TWaitForServer(), 'server ready')
let s:before = getline(1, '$')

" The text of module after command.
function! s:run(module, command, confirms, selects) abort
  call cursor(search('^module ' . a:module . '\>', 'nw'), 1)
  call cavim#config_set({'test_confirms': a:confirms, 'test_selects': a:selects})
  execute a:command
  let l:at = search('^module ' . a:module . '\>', 'nw')
  let l:text = getline(l:at, search('^endmodule', 'nW'))
  let l:text = l:text[: index(l:text, 'endmodule')]
  if executable('iverilog')
    call writefile(s:synthesized(getline(1, '$')), s:dir . '/synth.v')
    let l:out = systemlist('iverilog -g2012 -Wimplicit -t null ' . shellescape(s:dir . '/synth.v'))
    call TEqual(l:out, [], a:command . ': compiles as synthesis reads it, no implicit wire')
  endif
  return l:text
endfunction

function! s:undo(what) abort
  call cavim#config_set({'test_confirms': [1]})
  CvUndo
  call TEqual(getline(1, '$'), s:before, a:what . ': undone')
endfunction

" The lines without the regions.
function! s:synthesized(lines) abort
  let l:text = substitute(join(a:lines, "\n"), '\%(//\|/\*\) \a* translate_off\_.\{-}translate_on\%( \*/\)\=', '', 'g')
  return split(l:text, "\n")
endfunction

" Behind the header with its comment, and at the start of the list of u_src.
call TEqual(s:run('gpar', 'CvConnectGroup u_src.m u_dst.s link', [1], []), [
      \ 'module gpar (',
      \ '  input logic clk_i',
      \ ');',
      \ '  wire [7:0] link_data;',
      \ '  wire link_valid;',
      \ ' // synopsys translate_off',
      \ '  initial $display("gpar");',
      \ '  // synopsys translate_on',
      \ '  src u_src (',
      \ '    .m_data_o (link_data),',
      \ '    .m_valid_o (link_valid),',
      \ '    .clk_i (clk_i)',
      \ '    // synopsys translate_off',
      \ '    , .dbg_o (dbg)',
      \ '    // synopsys translate_on',
      \ '  );',
      \ '  dst u_dst (',
      \ '    .clk_i (clk_i),',
      \ '    .s_data_i (link_data),',
      \ '    .s_valid_i (link_valid)',
      \ '  );',
      \ 'endmodule'], ':CvConnectGroup')
call s:undo('group')

call TEqual(s:run('epar', 'CvConnectExport u_exp.m m', [1], []), [
      \ 'module epar (',
      \ '    output logic [7:0] m_data_o,',
      \ '    output logic m_valid_o,',
      \ '  input  logic clk_i',
      \ '  // synopsys translate_off',
      \ '  , output logic dbg_o',
      \ '  // synopsys translate_on',
      \ ');',
      \ '  src u_exp (',
      \ '    .m_data_o (m_data_o),',
      \ '    .m_valid_o (m_valid_o),',
      \ '    .clk_i (clk_i)',
      \ '    // synopsys translate_off',
      \ '    , .dbg_o (dbg_o)',
      \ '    // synopsys translate_on',
      \ '  );',
      \ 'endmodule'], ':CvConnectExport')
call s:undo('export')

" A new output of cnt.
call cursor(1, 1)
let s:at = search('^  output logic       dbg_o', 'w')
call setline(s:at, getline(s:at) . ',')
call append(s:at, '  output logic [7:0] cnt_o')
let s:before = getline(1, '$')
silent write
call TEqual(s:run('par', 'CvUpdate cnt', [3, 1], [1, 0]), [
      \ 'module par (',
      \ '  input  logic clk_i,',
      \ '  output logic ov_o',
      \ ');',
      \ '  logic dbg;',
      \ '  // synopsys translate_off',
      \ '  initial $display("par");',
      \ '  // synopsys translate_on',
      \ '  wire [7:0] u_cnt_cnt_o;',
      \ '  cnt u_cnt (',
      \ '    .clk_i (clk_i),',
      \ '    .ov_o  (ov_o),',
      \ '    .dbg_o (dbg),',
      \ '    .cnt_o (u_cnt_cnt_o)',
      \ '  );',
      \ '',
      \ '  wire u_end_ov_o;',
      \ '  wire [7:0] u_end_cnt_o;',
      \ '  // the second one',
      \ '  cnt u_end (',
      \ '    .ov_o  (u_end_ov_o),',
      \ '    .cnt_o (u_end_cnt_o),',
      \ '    .clk_i (clk_i)',
      \ '    // synopsys translate_off',
      \ '    , .dbg_o (dbg)',
      \ '    // synopsys translate_on',
      \ '  );',
      \ '',
      \ '  // synthesis translate_off',
      \ '  initial $display("closed");',
      \ '  // synthesis translate_on',
      \ '',
      \ '  wire [7:0] u_mid_cnt_o;',
      \ '  // the third one',
      \ '  cnt u_mid (',
      \ '    .clk_i (clk_i),',
      \ '    /* pragma translate_off */',
      \ '    .dbg_o (dbg),',
      \ '    /* pragma translate_on */',
      \ '    .ov_o  (),',
      \ '    .cnt_o (u_mid_cnt_o)',
      \ '  );',
      \ '  wire [7:0] u_mac_cnt_o;',
      \ '  cnt u_mac (',
      \ '    .clk_i (clk_i),',
      \ '    .cnt_o (u_mac_cnt_o),',
      \ '    // synopsys translate_off',
      \ '    .dbg_o (dbg),',
      \ '    // synopsys translate_on',
      \ '    `OVF',
      \ '  );',
      \ 'endmodule'], ':CvUpdate')
call s:undo('update')

" Without the last connection of leg, the comma in front of the region would be one
" too many in synthesis.
call setline(search('^  output logic last_o', 'w'), '  output logic done_o')
call setline(search('last_o = clk_i', 'w'), '  assign dbg_o = clk_i, done_o = clk_i;')
let s:before = getline(1, '$')
silent write
messages clear
call cavim#config_set({'test_confirms': [1], 'test_selects': [1, 0]})
CvUpdate leg
call TMatch(execute('messages'), 'cannot remove a binding behind a translate_off region at lpar\.u_leg', 'the last connection goes: told')
call TEqual(getline(1, '$'), s:before, 'the last connection goes: nothing changed')
call TDone('test_synth_regions')

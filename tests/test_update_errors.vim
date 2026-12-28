" Errors that hide no instance of the module do not stop CvUpdate: a vendor's
" cell without source, a module that nobody instantiates, a `.*` that lacks the
" very port that is new.  The preview names the first.  Instances that one could
" hide are taken from the text; it stops where the text does not have them, and
" at an edit that would make a new error.
execute 'source' fnameescape(expand('<sfile>:p:h') . '/lib.vim')
set nomore hidden
let s:d = TCopyFixture('update_errors')
let s:chip = s:d . '/chip.sv'
let s:before = readfile(s:chip)
execute 'edit' fnameescape(s:d . '/unit.sv')
call TTrue(TWaitForServer(), 'server ready')
call cavim#lsp#wait_parsed(bufnr('%'), 10000)
function! s:update(confirms) abort
  messages clear
  call cavim#config_set({'test_selects': [1, 0], 'test_confirms': a:confirms})
  CvUpdate unit
  return execute('messages')
endfunction

call TTrue(s:update([0]) !~# 'by hand', 'the wildcard is no reason to leave one out')
let s:preview = join(get(g:, 'cavim_last_confirm_preview', []), "\n")
call TMatch(s:preview, "note: 2 error(s) in the design, no instance of unit depends on them; first: .*chip.sv:8: unknown module 'SRAM_VENDOR'", 'the preview names the error')
call TMatch(s:preview, '\.go', 'and shows the update')
call TMatch(s:preview, 'u_wild  (has \.\*: written beside it)\n *+ \.go()', 'also beside a wildcard')
call TEqual(readfile(s:chip), s:before, 'nothing written yet')

" In a condition above an instance of it, which is what decides on that one.
call writefile(['module star (input wire clk, output wire done);', '    if (WILD) begin : g_wild',
      \ '        unit u_wild (.*);', '    end', 'endmodule'], s:d . '/star.sv')
call s:update([0])
let s:preview = join(g:cavim_last_confirm_preview, "\n")
call TMatch(s:preview, "note: 3 error(s) in the design, the instances of unit that they may hide are taken from the text; first: .*star.sv:2: use of undeclared identifier 'WILD'", 'an error that may hide an instance is named')
call TMatch(s:preview, 'note: 1 instance(s) taken from the text, not elaborated: an error leaves open what is in use there', 'and why it is from the text')
call TMatch(s:preview, 'chip\.u_named.*\n *+ \.go()', 'the others are updated')
call TMatch(s:preview, 'star\.g_wild\.u_wild  (has \.\*: written beside it)', 'and the instance below it too')
call TEqual(readfile(s:chip), s:before, 'nothing written yet')

" The ports that an unknown macro connects are not known: that stops it.
call writefile(['module star (input wire clk, output wire done);', '    unit u_wild (`CLOCKS .done(done));', 'endmodule'], s:d . '/star.sv')
call TMatch(s:update([1]), 'fix this error first: .*star.sv:2: unknown macro', 'a list of ports that is not known stops it')
call TEqual([readfile(s:chip), len(readfile(s:d . '/star.sv'))], [s:before, 3], 'and nothing is written')

" A file that is not there may have an instance, but none that can be edited.
let s:lacking = ['module star (input wire clk, output wire done);', '`include "made_by_a_script.vh"',
      \ '    wire [`WIDTH_FROM_THERE-1:0] x;', '    unit u_wild (.*);', 'endmodule']
call writefile(s:lacking, s:d . '/star.sv')
call s:update([0])
let s:preview = join(g:cavim_last_confirm_preview, "\n")
call TMatch(s:preview, 'note: \d\+ error(s) in the design, an instance of unit in the missing file is not updated; first: .*star.sv:2: .*made_by_a_script.vh', 'a missing file is named')
call TMatch(s:preview, 'star\.u_wild  (has \.\*: written beside it)', 'and the others are updated')
" The same condition around something else.
call writefile(['module star (input wire clk, output wire done);', '    if (WILD) begin : g_wild',
      \ '        SRAM_VENDOR u_ram ();', '    end', 'endmodule'], s:d . '/star.sv')

" What needs an update is worked out once.
execute 'profile start' fnameescape(s:d . '/profile')
profile func cavim#impact#updates
call s:update([0])
profile dump
profile stop
call TMatch(join(readfile(s:d . '/profile'), "\n"), 'FUNCTION  cavim#impact#updates()\n.\{-}Called 1 time\n', 'a scan is looked through once')
call s:update([1, 1])
call TMatch(join(readfile(s:chip), "\n"), '\.done (done),\n        \.go   ()', 'updated in spite of them')

" And with a file missing: it writes the instance beside that.
call writefile(s:lacking, s:d . '/star.sv')
call s:update([1, 1])
call TMatch(join(readfile(s:d . '/star.sv'), "\n"), 'unit u_wild (\_s*\.\*,\_s*\.go\s*()\_s*);', 'the instance beside the missing file has the port')

" Files of the filelist that are not there: the same.
call writefile(['module unit (input wire clk, input wire go, input wire stop, output wire done);', 'assign done = clk & go;', 'endmodule'], s:d . '/unit.sv')
call writefile(readfile(s:d . '/files.f') + ['not_fetched.sv'], s:d . '/files.f')
set autoread
silent checktime
CvRescan
call s:update([0])
let s:preview = join(g:cavim_last_confirm_preview, "\n")
call TMatch(s:preview, 'note: 1 file(s) of the filelist not found, an instance in one is not updated; first: .*not_fetched.sv', 'a missing file of the filelist is named')
call TMatch(s:preview, 'chip\.u_named', 'and the instances are updated')

" Named connections with a comma after the last one are not by position.
call writefile(['module star (input wire clk, output wire done);', 'unit u_comma (.clk(clk), .go(clk), .done(done), );', 'endmodule'], s:d . '/star.sv')
execute 'silent checktime' bufnr(s:d . '/star.sv')
CvRescan
call s:update([0])
let s:text = join(g:cavim_last_confirm_preview, "\n") . execute('messages')
call TMatch(s:text, 'star\.sv:2  u_comma: a comma too many in the connections', 'an extra comma is the reason')
call TTrue(s:text !~# 'by position', 'and nothing is by position')
call TDone('test_update_errors')

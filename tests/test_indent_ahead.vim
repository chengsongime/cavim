" gg=G on a long file judges the plain lines ahead of it in batches (and none
" while typing): the indents are those of the rules.
execute 'source' fnameescape(expand('<sfile>:p:h') . '/lib.vim')
set nomore
let s:want = ['module big;']
for s:i in range(400)
  call extend(s:want, map([
        \ '  wire [3:0] a%d; //|< w', '  wire b%d;', '  assign b%d = foo(a%d[0], (c%d));', '  sub%d u_sub%d (',
        \ '    .clk (clk), //|< i', '    .a (a%d),', '    .b (b%d) //|> w', '  );', '  always @(posedge clk%d) begin',
        \ '    if (b%d) begin', '      q%d <= {a%d, 1''b0};', '    end else begin',
        \ '      q%d <= a%d +', '        b%d + 1;', '    end', '  end', '`ifdef F%d', '  wire f%d; // or', '`endif'],
        \ 'substitute(v:val, "%d", s:i, "g")'))
endfor
call add(s:want, 'endmodule')
enew
setlocal filetype=systemverilog shiftwidth=2 expandtab
let s:sid = filter(getscriptinfo({'name': 'indent/systemverilog.vim'}), 'v:val.name ==# resolve(g:cv_root) . "/indent/systemverilog.vim"')[0].sid
function! s:ahead() abort
  return getscriptinfo({'sid': s:sid})[0].variables.cv_ahead
endfunction

" Typed: nothing ahead of the cursor is looked at.
call setline(1, map(copy(s:want), 'trim(v:val)'))
call cursor(1, 1)
for s:i in range(60)
  execute "normal! owire typed_" . s:i . ";"
endfor
call TEqual(s:ahead(), [0, 0], 'typing judges its own lines only')
call TEqual(getline(3), '  wire typed_1;', 'typed')
silent 2,61delete _

silent normal! gg=G
call TTrue(s:ahead()[1] > 6000, 'a run judges the lines before it')
let s:got = getline(1, '$')
let s:bad = filter(range(len(s:want)), 's:got[v:val] !=# s:want[v:val]')
call TEqual(map(s:bad[: 3], '[v:val + 1, s:got[v:val], s:want[v:val]]'), [], 'indented by the rules')
call TDone('test_indent_ahead')

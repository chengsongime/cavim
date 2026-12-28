" A trace of one member of a struct: only the
" assignments that touch it, the members named, the common instances in the title.
execute 'source' fnameescape(expand('<sfile>:p:h') . '/lib.vim')
set nomore
let s:dir = TCopyFixture('trace_member')
execute 'edit' fnameescape(s:dir . '/top.sv')
call TTrue(TWaitForServer(), 'server ready')
let s:uri = cavim#lsp#buffer_uri()
for s:i in range(100)
  let s:r = cavim#lsp#execute('lazyverilog.signalTrace', [s:uri, 'top.g_clusters_0_cluster_g_sockets_0_socket.link_if.data', 'driver'])
  if s:r.ok && type(s:r.result) == v:t_dict && !empty(get(s:r.result, 'rows', [])) | break | endif
  sleep 100m
endfor
function! s:rows() abort
  return map(getloclist(0), '[v:val.lnum, v:val.text]')
endfunction

call search('assign out_if.data.uuid')
call search('uuid')
CvDriver
call TEqual(s:rows(), [[21, 'IN 1  link_if.data <- u_sender.hold_if.data  assign to .uuid from .uuid [candidate]']],
      \ 'one driver of one member, read at a glance')
call TMatch(getloclist(0, {'title': 1}).title, '^CvDriver top\.g_clusters_0_cluster_g_sockets_0_socket\.\S*data\.uuid  (names below g_clusters_0_cluster_g_sockets_0_socket; IN/OUT',
      \ 'the instances above are in the title')

CvDriver top.g_clusters_0_cluster_g_sockets_0_socket.link_if.data
call TEqual(sort(map(s:rows(), 'v:val[1]')), [
      \ 'IN 1  link_if.data <- u_sender.hold_if.data  assign to .data from .data [candidate]',
      \ 'IN 1  link_if.data <- u_sender.hold_if.data  assign to .eop from .eop [candidate]',
      \ 'IN 1  link_if.data <- u_sender.hold_if.data  assign to .uuid from .uuid [candidate]',
      \ ], 'the whole struct: each row names its member')

CvDriver top.g_clusters_0_cluster_g_sockets_0_socket.u_sender.hold_if.data.eop
call TEqual(s:rows(), [[19, "IN 1  hold_if.data <- constant 1'b1  assign to .eop [REG] [candidate]"]], 'a constant of the concatenation')
CvDriver top.g_clusters_0_cluster_g_sockets_0_socket.u_sender.hold_if.data.uuid
call TEqual(s:rows(), [[19, 'IN 1  u_sender.hold_if.data <- u_sender.id[3:0]  assign to .uuid [REG] [candidate]']], 'its own part of a concatenation')
CvCone top.id_out
call TTrue(empty(filter(s:rows(), 'v:val[1] =~# "byte_in"')), 'a cone stays in the member')
call TTrue(!empty(filter(s:rows(), 'v:val[1] =~# "top\\.g_clusters_0_cluster_g_sockets_0_socket\\.link_if\\.data <- .* to \\.uuid"')), 'nothing cut off when the top is all they share')
lclose

" A member behind an index that only the run knows: the signal to ask for.
call writefile(['module item_regs (input logic [3:0] d, output logic [3:0] q);', '    typedef struct packed { logic valid; logic [2:0] n; } item_t;',
      \ '    item_t [3:0] items;', '    always_comb begin', '        items = ''0;', '        for (int i = 0; i < 4; i++) items[i].valid = d[i];',
      \ '        for (int i = 0; i < 4; i++) q[i] = items[i].valid;', '    end', 'endmodule'], s:dir . '/items.sv')
call writefile(['items.sv'], s:dir . '/' . get(split(join(filter(readfile(s:dir . '/lazyverilog.toml'), 'v:val =~# "^vcode"')), '"'), 1), 'a')
CvRescan
execute 'edit' fnameescape(s:dir . '/items.sv')
for s:i in range(100)
  let s:r = cavim#lsp#execute('lazyverilog.signalTrace', [cavim#lsp#buffer_uri(), 'item_regs.items', 'driver'])
  if type(s:r.result) == v:t_dict && !empty(get(s:r.result, 'rows', [])) | break | endif
  sleep 100m
endfor
call cursor(7, stridx(getline(7), 'valid') + 1)
messages clear
CvDriver
call TMatch(execute('messages'), 'no signal at the cursor: valid (try :cvcone items)', 'names the signal around it')

" The names are cut in rows of every form, and only there.
let s:items = function('<SNR>' . getscriptinfo({'name': 'autoload/cavim/trace.vim'})[0].sid . '_items')
let s:texts = ['IN 1  top.u.a <- top.u.b  assign', 'OUT 12  top.u.a -> top.u.b', 'IN 2  other.a <- top.u.b  port',
      \ 'IN 3  top.u.a <- desktop.u.b  assign', 'IN 3  top.u.a <- constant 1  in top.u.x', 'IN 3  Top.u.a <- top.uu.b',
      \ 'IN 1  top.u.a[top.u.i] <- top.u.b  assign', 'cut at 100 rows']
call TEqual(map(s:items(map(copy(s:texts), '[0, v:key, v:val]'), [1], 'top.u.'), 'v:val.text'),
      \ ['IN 1  a <- b  assign', 'OUT 12  a -> b', 'IN 2  other.a <- b  port', 'IN 3  a <- desktop.u.b  assign',
      \ 'IN 3  a <- constant 1  in top.u.x', 'IN 3  Top.u.a <- top.uu.b', 'IN 1  a[top.u.i] <- b  assign', 'cut at 100 rows'],
      \ 'the common path is cut from the names alone')
call TDone('test_trace_member')

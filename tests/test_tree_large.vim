" A wide tree with repeated definitions. No timing threshold depends on CPU speed.
execute 'source' fnameescape(expand('<sfile>:p:h') . '/lib.vim')
set nomore hidden columns=160 scrolloff=0
let s:other = tempname()
call mkdir(s:other, 'p')
call writefile(['[design]', 'vcode = "design.f"'], s:other . '/lazyverilog.toml')
call writefile(['other.sv'], s:other . '/design.f')
call writefile(['module top; bank u_foreign(); endmodule',
      \ 'module bank; leaf u_wrong(); endmodule', 'module leaf; endmodule'], s:other . '/other.sv')
execute 'edit' fnameescape(s:other . '/other.sv')
call TTrue(TWaitForServer() && cavim#lsp#wait_parsed(bufnr('%')), 'foreign project parsed')
let s:dir = tempname()
call mkdir(s:dir, 'p')
call writefile(['[design]', 'vcode = "design.f"'], s:dir . '/lazyverilog.toml')
call writefile(['top.sv'], s:dir . '/design.f')
let s:lines = ['module top;'] + map(range(160), 'printf("bank u_%03d ();", v:val)')
      \ + ['endmodule', 'module bank;', 'leaf u_a ();', 'leaf u_b ();', 'endmodule', 'module leaf;', 'endmodule']
call writefile(s:lines, s:dir . '/top.sv')
execute 'edit' fnameescape(s:dir . '/top.sv')
let s:src = bufnr('%')
call TTrue(TWaitForServer(), 'ready')
call TTrue(cavim#lsp#wait_parsed(s:src), 'parsed')
let s:uri = cavim#lsp#buffer_uri()
let s:legacy = cavim#lsp#execute('lazyverilog.rtlTree',[s:uri]).result
call TEqual(s:legacy.file,s:uri,'definition belongs to current project')
call TEqual(len(s:legacy.children),160,'full protocol still returns every sibling')
call TEqual(len(s:legacy.children[159].children),2,'legacy grandchildren')
RtlTree
let s:tw = cavim#ui#window_for_buffer(cavim#ui#find_buffer('CavimRtlTree'))
call win_gotoid(s:tw)
call TMatch(getline(1),'Depth: 3 / Instance: 481','header counts whole design')
call TMatch(getline(3),'load','large tree help')
call TEqual(line('$'),132,'one page + root and header')
call TMatch(getline(4),'\[+32\]','more siblings')
call TMatch(getline(5),'\[+2\]','deferred grandchildren')
call TTrue(len(getmatches()) <= 8, 'matches batched by group')
let s:tick = b:changedtick
normal r
call TEqual(b:changedtick,s:tick,'unchanged refresh does not rewrite')
call cursor(4,1)
normal +
call TEqual(line('$'),164,'load remaining siblings')
call cursor(65,1)
normal +
call TMatch(getline(66),'(u_a)','expand one parent')
call TEqual(line('$'),166,'siblings stay shallow')
normal! zc
call cursor(98,5)
normal! zt
call cursor(102,8)
redraw
doautocmd CursorMoved
let s:view = winsaveview()
let s:here = getline('.')
let s:top = getline(s:view.topline)
let s:m = filter(getmatches(), 'v:val.group ==# "CavimRtlTreeModule"')
call TTrue(len(s:m)==1 && s:m[0].pos1[0] == s:view.topline, 'viewport recoloured')
call appendbufline(s:src,1,'bank u_new ();')
normal r
call TMatch(getline(5),'u_new','unsaved new sibling')
call TEqual(getline('.'),s:here,'cursor follows instance')
call TEqual(col('.'),8,'cursor byte column')
call TEqual(getline(winsaveview().topline),s:top,'scroll follows instance')
call TEqual(foldclosed(66),66,'closed subtree follows instance')
call cavim#config_set({'test_inputs':['u_159.u_b','does_not_exist','']})
normal f
call TMatch(getline(1),'1 hits','filtered count')
call TEqual(line('$'),6,'only matching branch and ancestors')
call cursor(6,1)
normal Y
call TEqual(getreg('"'),'top.u_159.u_b','filter searches unloaded branch and retains path')
normal f
call TMatch(getline(1),'0 hits','no matches')
normal f
call TMatch(getline(1),'0 hits','cancel keeps filter')
normal F
call TEqual(getline('.'),s:here,'clear restores cursor')
call TEqual(foldclosed(66),66,'clear restores folds')
call TEqual(getline(winsaveview().topline),s:top,'clear restores scroll')
call TTrue(getbufvar(s:src,'&modified'),'refresh never saves')
call cavim#config_set({'rtltree':{'depth':0}})
RtlTree
call TEqual(line('$'),487,'depth zero opts into full tree')
call TEqual(v:errmsg,'','no Vim errors')
call TDone('test_tree_large')

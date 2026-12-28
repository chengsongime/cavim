# 架构与协议

## 调用链

```
gvim (plugin/cavim.vim)
  ├── 标准 LSP: yegappan/lsp (autoload/lsp/*.vim) ── stdio JSON-RPC ──> lazyverilog-lsp
  └── 自定义命令: cavim#lsp#execute() ── rpc_a + 等待循环 ──────> lazyverilog-lsp
```

lazyverilog-lsp 是 C++ 写的服务端，解析 slang，负责格式化、lint、跳转、补全、RtlTree、
Interface、Connect、AutoInst/AutoArg/AutoFunc/AutoWire/AutoFF 等全部语义工作。本插件只做
UI、输入流程和编辑应用。

## 为什么用 rpc_a 而不是同步 rpc()

yegappan/lsp 原来的 `rpc()` 用 `ch_evalexpr()` 阻塞等回包。等待期间如果服务端发来
`textDocument/publishDiagnostics` 之类的通知，会先被 `ch_evalexpr` 取走，`rpc()` 拿到一个
没有 `result` 的 dict 就返回空，通知也丢了。本插件用 `rpc_a()` 注册回调，在 `sleep 5m`
循环里等回调置位，所有消息都按 LSP 路由处理。`ch_evalexpr()` 还有一个问题：回包紧跟在一条很长的
通知后面到达时，Vim 会一直等更多数据，直到超时。补丁 `lsp/0037` 让客户端自己的 `rpc()`（`gd`、`gr`、
重命名）也改用回调等待。调试时不要改回 `ch_evalexpr()`。

## 位置与编码

- 行列全部按 LSP 约定：行 0 起，列是 UTF-16 code unit。
- `cavim#lsp#utf16_to_byte()` / `byte_to_utf16()` 做换算。
- WorkspaceEdit 应用在 `cavim#lsp#apply_text_edits_to_lines()`：把缓冲区看成 LSP
  文本文档（`join(lines, "\n")` 加 `'eol'` 的结尾换行），按字节偏移倒序替换，再转回行列表。
  LSP 的结尾换行对应 Vim 的 `'eol'`，不能变成多出来的一行空行。
- 应用后调 `cavim#lsp#sync_buffer(bnr)` 通知 yegappan/lsp 发 `didChange`，否则服务端
  文本状态会落后，下一次格式化会按旧文本返回整文件替换。

## 保存路径

服务端通过 `textDocument/willSaveWaitUntil` 执行 `[format].enable_format_on_save` 和
`[autoarg].autoarg_on_save`。yegappan/lsp 不实现该请求，所以
`autoload/cavim/lsp.vim:cavim#lsp#will_save()` 在 `BufWritePre` 里同步发
`textDocument/willSaveWaitUntil` 并应用返回的 TextEdit。

## 服务端命令参数

命令名和参数的顺序，看 `autoload/cavim/` 里的 `cavim#lsp#execute()` 调用，以及[上游](https://github.com/lazyverilog/LazyVerilog)的 `src/server.cpp`。参数都以 `workspace/executeCommand` 的
`arguments` 数组传递，多行列表拼成一个 `\n` 分隔字符串（如 Connect 的边界端口列表）。

## 视图 / 缓冲区约定

- 临时缓冲区都是 `buftype=nofile`、`bufhidden=hide`、`swapfile=0`、`buflisted=0`，按固定名字复用：
  `CavimRtlTree`、`CavimInterface`、`CavimSingleInterface`、
  `CavimLint`、`CavimPreview`。
- 高亮用窗口局部 `matchaddpos()`，匹配 ID 存在 `w:cavim_matches`，每次重绘前清掉。
  行内分片（RtlTree 的模块名、实例名、文件名）用字节列位置。
- 两个实例表格（Interface/Connect）的行宽按字节算，字段都是 ASCII；箭头和边框是多字节字符，
  用 `printf('%-Ns')` 和 `repeat()` 拼，和 Neovim 版 Lua 的 `string.format` 行为一致。

## 测试结构

- `tests/minimal.vim`：最小 vimrc，加载 yegappan/lsp、本插件和测试配置。
- `tests/lib.vim`：断言（`TTrue/TEqual/TMatch`）、`TCopyFixture()`、`TWaitForServer()`、
  `TDone()`。
- 每个 `tests/test_*.vim` 在独立无头 Vim 里跑，结束时 `TDone()` 写结果并以退出码表示成败。
- `scripts/run-tests.sh` 同时跑几个测试，可带名字过滤参数，用法见源码仓库的 `docs/BUILD.md`。
- 交互对话框用测试钩子绕过：`g:cavim.auto_confirm = 1` 跳过预览确认；
  `test_inputs` / `test_selects` 队列喂给 `input()` / `inputlist()`。

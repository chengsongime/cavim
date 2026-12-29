# 第三方代码和许可证

Cavim 自己的代码用 MIT 许可证，全文见 [LICENSE](LICENSE)。
下面这些内容来自别的项目，各按原来的许可证。

## 仓库里的文件

| 文件 | 来源 | 许可证 |
|---|---|---|
| `indent/systemverilog.vim` | [Vim](https://github.com/vim/vim) 9.2 的同名文件，有修改，改动处标了 `cavim` | Vim 许可证，全文见 [licenses/VIM-LICENSE.txt](licenses/VIM-LICENSE.txt) |
| `autoload/cavim/`、`plugin/` 的一部分 | 由 [LazyVerilog](https://github.com/lazyverilog/LazyVerilog) 的 Neovim 客户端移植成 Vim 脚本 | MIT，版权行在 [LICENSE](LICENSE) 里 |
| `scripts/extras/patches/lsp/` | 对 [yegappan/lsp](https://github.com/yegappan/lsp) 的补丁 | MIT |
| `scripts/el7/vim-patches/` | 对 [Vim](https://github.com/vim/vim) 9.2 的补丁，安装包里的 Vim 打了这些补丁 | Vim 许可证 |
| `scripts/extras/patches/vim-signify/` | 对 [vim-signify](https://github.com/mhinz/vim-signify) 的补丁 | MIT |
| `scripts/extras/patches/vim-vsnip/` | 对 [vim-vsnip](https://github.com/hrsh7th/vim-vsnip) 的补丁 | MIT |
| `scripts/extras/patches/vim-mark/` | 对 [vim-mark](https://github.com/inkarkat/vim-mark) 的补丁 | Vim 许可证 |
| `scripts/extras/patches/vim-ingo-library/` | 对 [vim-ingo-library](https://github.com/inkarkat/vim-ingo-library) 的补丁 | Vim 许可证 |
| `testdata/rtltree/`、`testdata/implicit/ip/m_leaf.sv`、`testdata/lint/m_top.sv` | LazyVerilog 的测试文件，部分有修改，见 [testdata/README.md](testdata/README.md) | MIT，版权行在 [LICENSE](LICENSE) 里 |
| `testdata/` 里的少数几行 | PULP common_cells、OpenTitan、Vortex 的参数名、默认值和宏，逐项列在 [testdata/README.md](testdata/README.md) | Solderpad 0.51、Apache 2.0 |
| `scripts/el7/bundle/licenses/` | 服务端用到的库的许可证原文 | 各文件自己写明 |

补丁里带有原项目的几行代码，所以按原项目的许可证。插件本身不在仓库里，
`scripts/fetch-extras.sh` 按锁定的版本下载，再打上补丁。

## 安装包里的程序

安装包另外带有 Vim、glibc、LazyVerilog 服务端、fzf、ripgrep、JetBrains Mono 字体和几个 Vim 插件。
每一项的版本、来源和许可证列在安装包的 `licenses/README.txt`，
它在源码仓库里是 [scripts/el7/bundle/licenses-README.txt](scripts/el7/bundle/licenses-README.txt)。

glibc 用 LGPL。它的源码包和安装包放在同一个发布页。

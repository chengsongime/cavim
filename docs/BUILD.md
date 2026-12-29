# 测试、编译和打包

给想改 Cavim 或自己打离线包的人看。只想使用的话，下载离线包即可，见[上手](QUICKSTART.md)。

命令都在仓库根目录运行。用到的外部文件的版本和校验值写在 `scripts/el7/pins.sh`、`scripts/el7/devel-rpms.txt` 和 `scripts/extras/pins.sh`。

## 服务端的源码还没有公开

离线包里的语言服务是上游 [LazyVerilog](https://github.com/lazyverilog/LazyVerilog) v2.3.2 加上本项目的改动，改动部分的源码目前没有公开。所以：

- 只用公开的源码，编出的是上游 v2.3.2。[功能对照](PARITY.md)里注明“包内服务端”的功能没有，对应的测试也通不过。
- 跑测试时，可以直接用离线包里编好的服务端，做法见下一节。

## 跑测试

先取插件和小工具（要联网，用到 git、curl、patch、unzip），默认放在 `build/extras`，这个目录要还不存在：

```sh
./scripts/fetch-extras.sh [目录]
```

再把离线包解压到任意目录，用它的服务端跑测试：

```sh
export CAVIM_SERVER_DIR=/path/to/cavim-el7-日期-提交号
./scripts/run-tests.sh              # 全部
./scripts/run-tests.sh test_docs    # 只跑名字里有 test_docs 的
```

需要 Vim 9。每个测试是一个没有界面的 Vim 进程，几个同时跑。可以用这些环境变量：

| 变量 | 默认 | 说明 |
|---|---|---|
| `CV_TEST_JOBS` | CPU 数的一半，最多 12 | 同时跑几个，`1` 为逐个跑 |
| `CV_TEST_RAM` | 不设 | `1` 时测试在 `/dev/shm` 里写文件，结束后搬到 `TMPDIR`（发布流程用：同时还有别的任务占着磁盘） |
| `CV_VIM` | `vim` | 用哪个 Vim |
| `CAVIM_SERVER_DIR` | `build/server-el7` | 服务端目录，用其中的 `bin/` |
| `CAVIM_EXTRAS` | `build/extras` | `fetch-extras.sh` 的输出目录 |

没有装 VCS、SpyGlass、Verdi 等工具时，用到它们的测试显示 `SKIPPED`。测试用的是 `testdata/` 的副本，不改原文件；结果在 `$TMPDIR/cavim-tests-<uid>/`（没有设 `TMPDIR` 时在 `/tmp` 下）。

改了功能请加一个测试 `tests/test_名字.vim`。已有的 `testdata/` 不要改，新情况加新目录。

## 编译 Vim

第一步在联网的机器上取 CentOS 7.9 的 devel 包和 Vim 源码：

```sh
python3 -I scripts/el7/fetch-devel-rpms.py build/rpms
. scripts/el7/pins.sh && curl -fL -o build/vim.tar.gz "$VIM_URL"
```

第二步在 CentOS 7 上编译。把 `build/rpms`、`build/vim.tar.gz`、`build-vim.sh`、`pins.sh` 和补丁目录 `vim-patches` 拷过去，后三样放在同一个目录。要有 gcc、make、patch、pkg-config、cpio、perl 和系统自带的 gtk2、X11、ncurses 运行库，不需要 root：

```sh
./build-vim.sh rpms vim.tar.gz vim-el7      # 参数：RPM 目录、源码包、输出目录
```

编译的中间文件在当前目录的 `vim-build` 里，用环境变量 `WORK` 可以换地方。最后把 `vim-el7` 拷回来，放在 `build/vim-el7`。

## 编译服务端

需要 podman，在 manylinux_2_28 容器里编译。源码要是一个 git 检出：

```sh
git clone --branch v2.3.2 https://github.com/lazyverilog/LazyVerilog ../LazyVerilog
CV_SERVER_JOBS=6 ./scripts/el7/build-server.sh ../LazyVerilog [输出目录]
```

输出目录默认是 `build/server-el7`。`CV_SERVER_JOBS` 是同时编译的文件数，默认是 CPU 数，最多 24，内存不够时调小。`CV_SERVER_TESTS=1` 会同时跑服务端自己的测试。用没有改动的上游 v2.3.2 走这一步，我们没有试过。

## 打离线包

要联网，除了取插件用到的工具，还要 python3 和 cpio。先提交改动，否则包名里的提交号后面会带 `-dirty`。

再写 `build/private-words.txt`：一行一个不能出现在包里的词，例如登录名、机器名。文件不能为空，也不要提交。包里有这些词时打包会停下。编译时用的目录也会留在程序里，写成 `/原目录 => /新目录`（两边一样长）的行，打包时会替换掉。

```sh
./scripts/el7/make-bundle.sh build/vim-el7 [输出目录]
```

输出目录默认是 `dist/`，得到 `cavim-el7-<日期>-<提交号>.tar.gz`、它的 `.sha256` 和 glibc 的源码包。发布时要带上 glibc 的源码包（LGPL 的要求）。服务端不在 `build/server-el7` 时用 `CV_SERVER_DIR` 指定，下载和中间文件的目录用 `BUILD_DIR` 指定。

打好后在 CentOS 7 上解压，进入目录检查一遍：

```sh
./install.sh
cavim-doctor                 # 新开一个终端再运行
xvfb-run -a cavim-selftest --eda   # 有 xvfb-run 时，gvim 的测试也会跑
```

## 报告问题

写到 [Issues](https://github.com/chengsongime/cavim/issues)。那里是公开的，不要贴公司的 RTL、工具日志和报告。

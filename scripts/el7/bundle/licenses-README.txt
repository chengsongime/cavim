What is in this bundle, and where its licence is
(paths from the top of the bundle; versions, commits and addresses in VERSION)

Cavim itself                MIT                licenses/Cavim.txt
  indent/systemverilog.vim  Vim licence        licenses/VIM-LICENSE.txt, a changed copy of Vim's file
Vim 9.2                     Vim licence        vim/share/vim/vim92/LICENSE        https://github.com/vim/vim
  Changed by the patches in licenses/vim-patches; :version says so.
  Some of its runtime files are left out (old release notes, tutors and languages).

glibc 2.28                  LGPL 2.1 or later  licenses/glibc
  The shared libraries in server/glibc are unmodified files of the Rocky Linux 8 package
  glibc-2.28-251.el8_10.55.1.x86_64.  Its source package glibc-2.28-251.el8_10.55.1.src.rpm is attached
  to the release that this bundle is from; it comes from
  https://dl.rockylinux.org/pub/rocky/8/BaseOS/source/tree/Packages/g/
  Another glibc can be used in its place: put its files into server/glibc.

LazyVerilog server tools    MIT                licenses/lazyverilog/LazyVerilog.txt
  Changed copy of https://github.com/lazyverilog/LazyVerilog
  Linked in, with the text in the same directory:
  slang                     MIT                slang.txt               https://github.com/MikePopoloski/slang
  BS::thread_pool 5.1.0     MIT                BS_thread_pool.txt      https://github.com/bshoshany/thread-pool
  Boost, expected-lite      Boost 1.0          boost-BSL-1.0.txt       https://www.boost.org
  fmt                       MIT                fmt.txt                 https://github.com/fmtlib/fmt
  mimalloc                  MIT                mimalloc.txt            https://github.com/microsoft/mimalloc
  toml++                    MIT                tomlplusplus.txt        https://github.com/marzer/tomlplusplus
  LspCpp                    MIT                lspcpp.txt              https://github.com/kuafuwang/LspCpp
    files of LLVM           Apache 2.0 with the exceptions of LLVM     Apache-2.0-LLVM.txt
    files of marl (Google)  Apache 2.0         the first part of Apache-2.0-LLVM.txt
    RapidJSON               MIT, BSD           rapidjson.txt           https://github.com/Tencent/rapidjson
    asio 1.36.0             Boost 1.0          asio.txt                https://github.com/chriskohlhoff/asio
    cpp-netlib uri          Boost 1.0          cpp-netlib-uri.txt      https://github.com/cpp-netlib/uri
    utfcpp                  Boost 1.0          utfcpp.txt              https://github.com/nemtrif/utfcpp
  libstdc++ and libgcc      GPL 3 with the GCC Runtime Library Exception   https://gcc.gnu.org

fzf 0.75.0                  MIT                vim/share/vim/vimfiles/pack/cavim/opt/fzf/LICENSE
  Unmodified program of https://github.com/junegunn/fzf/releases/tag/v0.75.0
  Linked in:
  Go 1.27.3 runtime         BSD                https://github.com/golang/go/blob/go1.27.3/LICENSE
  golang.org/x/sys 0.35.0   BSD                https://github.com/golang/sys/blob/v0.35.0/LICENSE
  golang.org/x/term 0.34.0  BSD                https://github.com/golang/term/blob/v0.34.0/LICENSE
  fastwalk 1.0.14           MIT                https://github.com/charlievieth/fastwalk/blob/v1.0.14/LICENSE
  go-shellwords             MIT                https://github.com/junegunn/go-shellwords/blob/2aa3b3277741/LICENSE
  go-isatty 0.0.24          MIT                https://github.com/mattn/go-isatty/blob/v0.0.24/LICENSE
  uniseg 0.4.7              MIT                https://github.com/rivo/uniseg/blob/v0.4.7/LICENSE.txt

ripgrep 16.0.0              MIT or Unlicense   licenses/rg
  Unmodified program of https://github.com/BurntSushi/ripgrep/releases/tag/16.0.0
  Linked in:
  PCRE2 10.46               BSD                https://github.com/PCRE2Project/pcre2/blob/pcre2-10.46/LICENCE.md
  jemalloc 5.3.1            BSD                https://github.com/jemalloc/jemalloc/blob/5.3.1/COPYING
  musl                      MIT                https://musl.libc.org
  Rust standard library     MIT or Apache 2.0  https://github.com/rust-lang/rust
  Rust crates (aho-corasick, bstr, encoding_rs, memchr, memmap2, pcre2, regex-automata, regex-syntax,
  simdutf8, termcolor, textwrap, walkdir and others), under MIT, Apache 2.0 or the Unlicense,
  encoding_rs also under BSD.  All with their versions:
  https://github.com/BurntSushi/ripgrep/blob/16.0.0/Cargo.lock

JetBrains Mono 2.304        OFL 1.1            licenses/JetBrainsMono  https://github.com/JetBrains/JetBrainsMono

Vim plugins, in vim/share/vim/vimfiles/pack/cavim/opt
  lsp (changed)             MIT                lsp/LICENSE             https://github.com/yegappan/lsp
  vim-signify (changed)     MIT                vim-signify/LICENSE     https://github.com/mhinz/vim-signify
  vim-vsnip (changed)       MIT                vim-vsnip/LICENSE       https://github.com/hrsh7th/vim-vsnip
  fzf, fzf.vim              MIT                fzf/LICENSE, fzf.vim/LICENSE   https://github.com/junegunn/fzf.vim
  vim-easy-align            MIT                head of its files       https://github.com/junegunn/vim-easy-align
  vim-mark (changed)        Vim licence        licenses/VIM-LICENSE.txt   https://github.com/inkarkat/vim-mark
  vim-ingo-library (changed, only the part that vim-mark needs)
                            Vim licence        licenses/VIM-LICENSE.txt   https://github.com/inkarkat/vim-ingo-library
  vim-surround              Vim licence        licenses/VIM-LICENSE.txt   https://github.com/tpope/vim-surround
  vim-repeat                Vim licence        licenses/VIM-LICENSE.txt   https://github.com/tpope/vim-repeat
  Our changes are the files in start/cavim/scripts/extras/patches (beside opt).

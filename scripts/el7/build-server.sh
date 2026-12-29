#!/bin/bash
# Build the cavim server tools from source the way upstream builds its
# linux-x64-static release (.github/workflows/release.yml): manylinux_2_28
# container (AlmaLinux 8, glibc 2.28), -static-libgcc -static-libstdc++, strip,
# glibc floor <= 2.28.  The bundle runs them with its own glibc 2.28.
#
#   scripts/el7/build-server.sh <lazyverilog-src> [out-dir]
#
# <lazyverilog-src>: a git checkout of upstream LazyVerilog (our branch on top
# of it).  out-dir (default build/server-el7) gets bin/ and build-info.txt;
# make-bundle.sh takes it with CV_SERVER_DIR=<out-dir>.
# Needs podman.  Set CV_SERVER_TESTS=1 to run upstream's ctest in the container
# as well.
set -euo pipefail
# shellcheck source=pins.sh
. "$(dirname "${BASH_SOURCE[0]}")/pins.sh"
here=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
src=$(cd "$1" && pwd)
out=$(mkdir -p "${2:-build/server-el7}" && cd "${2:-build/server-el7}" && pwd)
image=${CV_SERVER_IMAGE:-$SERVER_IMAGE}
jobs=${CV_SERVER_JOBS:-$(( $(nproc) > 24 ? 24 : $(nproc) ))}
tools="lazyverilog-lsp lazyverilog-fmt lazyverilog-lint lazyverilog-rtltree"

commit=$(git -C "$src" rev-parse HEAD)
describe=$(git -C "$src" describe --tags --always --dirty)
mkdir -p "$out/cmake" "$out/bin"

podman run --rm --userns=keep-id \
  -v "$src:/src:ro,z" -v "$out:/out:z" -v "$here/bundle/licenses:/texts:ro,z" -w /out/cmake \
  -e jobs="$jobs" -e tools="$tools" -e tests="${CV_SERVER_TESTS:-0}" \
  "$image" bash -euo pipefail -c '
    export HOME=/out/home; mkdir -p "$HOME"
    git config --global --add safe.directory "*"
    # Small: 16 MB instead of 20 with -O3 and all functions, and as fast.
    small="-O2 -DNDEBUG -ffunction-sections -fdata-sections"
    cmake -S /src -B . -DCMAKE_BUILD_TYPE=Release \
      -DLAZYVERILOG_ONE_BINARY=ON \
      -DCMAKE_C_FLAGS_RELEASE="$small" -DCMAKE_CXX_FLAGS_RELEASE="$small" \
      -DCMAKE_EXE_LINKER_FLAGS="-static-libgcc -static-libstdc++ -Wl,--gc-sections -Wl,-O1" >/dev/null
    # A build that was killed leaves empty objects, newer than their sources.
    # They link: a file of tests was once missing from the test program so.
    find . -name "*.o" -size 0 -exec touch -d @0 {} +
    # A failed build leaves the tools of the last one behind: stop there.
    if ! cmake --build . --parallel "$jobs" > build.log 2>&1; then
      grep -E -A6 "error|Error " build.log | head -80
      echo "compile failed (cmake/build.log)"; exit 1
    fi
    grep -E "warning: unused|Linking CXX executable" build.log || true
    # A new file renamed over the old one: a server still running from bin/
    # (an editor, a test left behind) would make cp fail with "Text file busy".
    # lazyverilog-lsp is all of them, the other names are links to it: they share
    # nearly all of their code, and as four programs they were 57 MB.
    for t in $tools; do
      if [ "$t" = lazyverilog-lsp ]; then cp "$t" "/out/bin/.$t.new"; strip "/out/bin/.$t.new"
      else ln -sfn lazyverilog-lsp "/out/bin/.$t.new"; fi
      mv -fT "/out/bin/.$t.new" "/out/bin/$t"
    done
    for t in $tools; do
      max=$(objdump -T "/out/bin/$t" | grep -oE "GLIBC_[0-9.]+" | sort -Vu | tail -1)
      printf "%s\n" "$max" GLIBC_2.28 | sort -VC || { echo "$t needs $max (> 2.28)"; exit 1; }
      if objdump -T "/out/bin/$t" | grep -q GLIBCXX_; then echo "$t needs a shared libstdc++"; exit 1; fi
      echo "$t: glibc floor $max, libstdc++ static"
    done
    # Licence texts of what is linked in (make-bundle.sh ships them).
    mkdir -p /out/licenses
    cp /src/LICENSE /out/licenses/LazyVerilog.txt
    for d in _deps/*-src; do
      n=$(basename "$d" -src); [ "$n" = catch2 ] && continue
      for l in "$d"/LICENSE "$d"/LICENSE.txt "$d"/LICENSE_1_0.txt; do
        if [ -f "$l" ]; then cp "$l" "/out/licenses/$n.txt"; fi
      done
    done
    cp _deps/slang-src/LICENSES/BSL-1.0.txt /out/licenses/boost-BSL-1.0.txt
    t=_deps/lspcpp-src/third_party
    cp $t/rapidjson/license.txt /out/licenses/rapidjson.txt
    cp $t/uri/LICENSE_1_0.txt /out/licenses/cpp-netlib-uri.txt
    cp $t/utfcpp/LICENSE /out/licenses/utfcpp.txt
    { cat $t/asio/COPYING; echo; cat $t/asio/LICENSE_1_0.txt; } > /out/licenses/asio.txt
    # The sources name these licences but do not have their texts.
    cp /texts/BS_thread_pool.txt /texts/Apache-2.0-LLVM.txt /out/licenses/
    if [ "$tests" = 1 ]; then ctest --test-dir . --output-on-failure -j "$jobs" | tail -5; fi
    { cat /etc/redhat-release; gcc --version | head -1; cmake --version | head -1; } > /out/toolchain.txt
  '

{
  echo "source: $describe ($commit)"
  echo "image: $image"
  sed 's/^/toolchain: /' "$out/toolchain.txt"
  for t in $tools; do echo "sha256: $(cd "$out/bin" && sha256sum "$t")"; done
} > "$out/build-info.txt"
cat "$out/build-info.txt"

# Inputs of the bundle that are not in git, by hash.  Sourced by the scripts that
# build and release it.  The -devel rpms are in devel-rpms.txt, the extra plugins
# in scripts/extras/pins.sh.
# shellcheck shell=bash disable=SC2034

# https://github.com/vim/vim: a new version needs a new acceptance.
VIM_TAG=v9.2.1611
VIM_URL=https://github.com/vim/vim/archive/refs/tags/$VIM_TAG.tar.gz
VIM_SHA256=a4478176d1fc0d3adcef3ccdb32c72c8fd6179773253508d359e293613376be4

# The container the server tools are built and unit-tested in.
SERVER_IMAGE=quay.io/pypa/manylinux_2_28_x86_64@sha256:70ef1f19865cfe172f19bc340a8937d119f29a00822803ae3f1880a6e5ae4de7

# The shared libraries that the server tools run with, and the source package
# they were built from, which the licence (LGPL) asks for: a release has it
# beside the bundle.  Always the two of one version.
GLIBC_RPM=glibc-2.28-251.el8_10.55.1.x86_64.rpm
GLIBC_URL=https://dl.rockylinux.org/pub/rocky/8/BaseOS/x86_64/os/Packages/g/$GLIBC_RPM
GLIBC_SHA=178f19d3a81261ee618aca222b731c599be74c9d00b8f2fb1108c0b50cd73e84
GLIBC_SRC_RPM=glibc-2.28-251.el8_10.55.1.src.rpm
GLIBC_SRC_URL=https://dl.rockylinux.org/pub/rocky/8/BaseOS/source/tree/Packages/g/$GLIBC_SRC_RPM
GLIBC_SRC_SHA=1bb9f48c6c045169e8c1789534ee0cf05261114ddec4d892dad5a1f503c4770f

# One value for our patches of Vim (vim-patches/*.patch, in the order of their names).
vim_patches_id() { cat "$1"/*.patch | sha256sum | cut -d' ' -f1; }

# One value for a set of rpms: their hashes, sorted, on standard input.
rpms_id() { sort | sha256sum | cut -d' ' -f1; }

#!/usr/bin/env bash
# Build OpenSTA (with CUDD) into $PREFIX. Used by CI; the revisions are the
# ones the results in this repo were produced with.
#   Ubuntu 24.04 packages: cmake g++ tcl-dev tcl swig bison flex libfl-dev libeigen3-dev zlib1g-dev
set -euo pipefail
PREFIX=${PREFIX:-$HOME/opensta}
CUDD_REV=d47718fedea39fa2ef7d4907432b92b032a8ff72
STA_REV=499e6e723c6a9aa341673a36d619104fa6822b23
W=$(mktemp -d)
cd "$W"
git clone -q https://github.com/The-OpenROAD-Project/cudd.git cudd
git -C cudd checkout -q "$CUDD_REV"
(cd cudd && autoreconf -fi >/dev/null 2>&1 || true; ./configure --prefix="$PREFIX/cudd" >/dev/null && make -j"$(nproc)" >/dev/null && make install >/dev/null)
git clone -q https://github.com/parallaxsw/OpenSTA.git opensta
git -C opensta checkout -q "$STA_REV"
cmake -S opensta -B opensta/build -DCMAKE_BUILD_TYPE=Release -DCUDD_DIR="$PREFIX/cudd" \
      -DCMAKE_INSTALL_PREFIX="$PREFIX" >/dev/null
cmake --build opensta/build -j"$(nproc)" >/dev/null
cmake --install opensta/build >/dev/null
"$PREFIX/bin/sta" -version

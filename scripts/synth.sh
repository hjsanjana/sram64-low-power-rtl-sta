#!/usr/bin/env bash
# Synthesize sram64 to sky130_fd_sc_hd with Yosys.
#   scripts/synth.sh <ARCH 0|1|2> [DEPTH=256] [PERIOD_PS=5000]
# Writes build/<arch>_<depth>/netlist.v and synth.log. The module hierarchy is
# kept so area and power can be broken down by block.
set -euo pipefail
ROOT=$(cd "$(dirname "$0")/.." && pwd)
ARCH=${1:?arch}; DEPTH=${2:-256}; PERIOD=${3:-5000}
LIB=${LIB:-$ROOT/pdk/sky130_fd_sc_hd__tt_025C_1v80.lib}
BUILD=${BUILD:-$ROOT/build}/arch${ARCH}_d${DEPTH}
AW=$(python3 -c "import math; print(int(math.log2($DEPTH)))")
mkdir -p "$BUILD"
# ABC constraints: how strongly module inputs are driven and what outputs load
cat > "$BUILD/abc.constr" <<EOC
set_driving_cell sky130_fd_sc_hd__buf_2
set_load 0.015
EOC
# map for speed, then build fanout buffer trees and size gates. This stands in
# for the resizer of a place-and-route flow, which is not available here.
ABC_SCRIPT="+strash;&get -n;&st;&dch -f;&nf {D};&put;buffer -c -N 8;topo;stime -c;upsize -c {D};dnsize -c {D}"
yosys -q -l "$BUILD/synth.log" -p "
  read_liberty -lib -overwrite \"$LIB\"
  read_verilog -sv -DSYNTH_ICG \"$ROOT/rtl/sram_icg.v\" \"$ROOT/rtl/sram_iso.v\" \"$ROOT/rtl/sram_array.v\" \"$ROOT/rtl/sram_rdmux.v\" \"$ROOT/rtl/sram64.v\"
  chparam -set ARCH $ARCH -set DEPTH $DEPTH -set AW $AW sram64
  hierarchy -check -top sram64
  synth -top sram64
  dfflibmap -liberty \"$LIB\"
  opt
  abc -liberty \"$LIB\" -constr \"$BUILD/abc.constr\" -dont_use sky130_fd_sc_hd__lpflow_* -dont_use sky130_fd_sc_hd__probe* -D $PERIOD -script \"$ABC_SCRIPT\"
  hilomap -singleton -hicell sky130_fd_sc_hd__conb_1 HI -locell sky130_fd_sc_hd__conb_1 LO
  opt_clean -purge
  tee -o \"$BUILD/stat.txt\" stat -liberty \"$LIB\"
  write_verilog -noattr -noexpr -nohex -nodec \"$BUILD/netlist.v\"
"
echo "arch=$ARCH depth=$DEPTH: $(grep -E 'Chip area for top module' "$BUILD/stat.txt" | tail -1)"

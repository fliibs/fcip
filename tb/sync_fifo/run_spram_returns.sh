#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/../.."
out=${1:-obj_dir/spram_returns}
mkdir -p "$out"
verilator -Wno-fatal --assert --top-module spram_returns --cc --exe \
    -Mdir "$out" -f tb/sync_fifo/spram_returns.f \
    tb/sync_fifo/spram_returns.sv "$PWD/tb/sync_fifo/spram_returns.cpp"
make -C "$out" -f Vspram_returns.mk -j1
"$out/Vspram_returns"

#!/usr/bin/env bash
# Regenerates the Lean model (LeanRV64D.lean and LeanRV64D/) from the pinned sources: sail-riscv's
# own Lean target, run by the pinned Sail.
#
# Needs Sail at SAIL_REV, installed with opam (see README.md), cmake and z3.
set -euo pipefail

# Sail's development version.
SAIL_REV=98019c64957d163355ee27ea542cb5c41e0c5274

# sail-riscv at the commit before #2101 (2026-11-18).
SAIL_RISCV_URL=https://github.com/riscv/sail-riscv.git
SAIL_RISCV_REV=a912dcdcc10599481edfbb9849b0f5a9e69dd0b5

# sail-riscv's default 64-bit configuration, with every extension it implements.
TARGET=generated_lean_rv64d
OUT_NAME=Lean_RV64D

ROOT="$(cd "$(dirname "$0")" && pwd)"
BUILD="$ROOT/build"
RISCV="$BUILD/sail-riscv"

# the Sail on the path must be the pinned one
if ! opam pin list 2>/dev/null | grep -E '^sail\.' | grep -q "$SAIL_REV"; then
  echo "Sail is not pinned at $SAIL_REV: see README.md, Regenerating." >&2
  exit 1
fi
eval "$(opam env)"

# sail-riscv at the pinned commit
if [ ! -d "$RISCV/.git" ]; then
  git clone -q "$SAIL_RISCV_URL" "$RISCV"
fi
git -C "$RISCV" fetch -q origin
git -C "$RISCV" checkout -q "$SAIL_RISCV_REV"

# generate, with sail-riscv's own Lean target and flags
cd "$RISCV"
cmake -S . -B build -DCMAKE_BUILD_TYPE=RelWithDebInfo -Wno-deprecated > /dev/null
cmake --build "$RISCV/build" --target "$TARGET"

# copy the generated sources, and sail-riscv's licence, which covers them
OUT="$RISCV/build/model/$OUT_NAME"
rm -rf "$ROOT/LeanRV64D" "$ROOT/LeanRV64D.lean"
cp -R "$OUT/LeanRV64D" "$OUT/LeanRV64D.lean" "$ROOT/"
cp "$RISCV/LICENCE" "$ROOT/LICENCE-sail-riscv"

echo "Generated from sail-riscv $SAIL_RISCV_REV with Sail $SAIL_REV."

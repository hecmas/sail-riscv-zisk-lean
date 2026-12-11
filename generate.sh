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

# sail-riscv's 64-bit Lean target, on ZisK's profile (config/zisk_profile.py).
TARGET=generated_lean_rv64d
OUT_NAME=Lean_RV64D

ROOT="$(cd "$(dirname "$0")" && pwd)"
BUILD="$ROOT/build"
RISCV="$BUILD/sail-riscv"

# the Sail on the path must be the pinned one: either opam reports the commit (a recent opam, or a
# pin made by commit), or the checkout opam is pinned to is at it (an older opam prints only #HEAD)
SAIL_PIN="$(opam pin list 2>/dev/null | grep -E '^sail\.' || true)"
SAIL_SRC="$(printf '%s\n' "$SAIL_PIN" | sed -n 's|.*git+file://\([^# ]*\).*|\1|p')"
if ! printf '%s\n' "$SAIL_PIN" | grep -q "$SAIL_REV" &&
   ! { [ -n "$SAIL_SRC" ] && [ "$(git -C "$SAIL_SRC" rev-parse HEAD 2>/dev/null)" = "$SAIL_REV" ]; }; then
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

# ZisK's profile, made from the pinned sail-riscv's default configuration.
python3 "$ROOT/config/zisk_profile.py" build/config/rv64d_v256_e64.json "$ROOT/config/zisk_riscv_config.json"
cp "$ROOT/config/zisk_riscv_config.json" build/config/rv64d_v256_e64.json

cmake --build "$RISCV/build" --target "$TARGET"

OUT="$RISCV/build/model/$OUT_NAME"

# the lean-sail the pinned Sail emits for must be the one lakefile.toml requires
toml_value() { sed -n "s/^$1 *= *\"\(.*\)\".*/\1/p" "$2"; }
EMITTED_URL="$(toml_value git "$OUT/lakefile.toml")"
EMITTED_REV="$(toml_value rev "$OUT/lakefile.toml")"
REQUIRED_REV="$(toml_value rev "$ROOT/lakefile.toml")"
EMITTED_COMMIT="$(git ls-remote "$EMITTED_URL" "$EMITTED_REV" "$EMITTED_REV^{}" | tail -n 1 | cut -f 1)"
EMITTED_COMMIT="${EMITTED_COMMIT:-$EMITTED_REV}"
if [ -z "$EMITTED_REV" ] || [ "$EMITTED_COMMIT" != "$REQUIRED_REV" ]; then
  echo "Sail emits for lean-sail $EMITTED_REV ($EMITTED_COMMIT), but lakefile.toml requires" >&2
  echo "$REQUIRED_REV: update lakefile.toml, lake-manifest.json and README.md. Nothing was copied." >&2
  exit 1
fi

# copy the generated sources, and sail-riscv's licence, which covers them
rm -rf "$ROOT/LeanRV64D" "$ROOT/LeanRV64D.lean"
cp -R "$OUT/LeanRV64D" "$OUT/LeanRV64D.lean" "$ROOT/"
cp "$RISCV/LICENCE" "$ROOT/LICENCE-sail-riscv"

# The edits of the generated Lean. Sail gives the page-table walk a termination
# measure, and in one of its instances (pt_walk_mutrec_vvv_zUservvvvF_zG_Stagev, in Vmem.lean) the
# walk is not recursive, so Lean warns that the measure is unused. A measure says nothing of
# what a function computes; the edit removes this one, and stops unless it finds it exactly once.
python3 - "$ROOT/LeanRV64D/Vmem.lean" <<'EOF'
import sys
path = sys.argv[1]
text = open(path).read()
measure = ("termination_by (let (_, _, _, _, _, _, level, _) :=\n"
           "  (sv_width, vpn, access, mxr, do_sum, pt_base, level, ext_ptw)\n"
           "level).toNat\n")
found = text.count(measure)
if found != 1:
    sys.exit(f"The unused measure of pt_walk_mutrec_vvv_zUservvvvF_zG_Stagev is in {path} "
             f"{found} times, not once: check whether the edit is still needed.")
open(path, "w").write(text.replace(measure, ""))
EOF

# The other edit. sail-riscv's Lean leaves the platform's reservation functions undefined (axioms
# in RiscvExtras.lean), and the reset calls one of them, cancel_reservation, so nothing could be
# proved of a run from a reset. The model keeps no reservation (ZisK has none), so cancelling it
# does nothing: the edit defines it as such. The other reservation functions stay axioms; only
# lr, sc and wrs.nto reach them.
python3 - "$ROOT/LeanRV64D/RiscvExtras.lean" <<'EOF'
import sys
path = sys.argv[1]
text = open(path).read()
axiom = "axiom cancel_reservation : Unit → SailM Unit\n"
found = text.count(axiom)
if found != 1:
    sys.exit(f"The axiom cancel_reservation is in {path} {found} times, not once: check whether "
             f"the edit is still needed.")
open(path, "w").write(text.replace(axiom, "def cancel_reservation (_ : Unit) : SailM Unit := pure ()\n"))
EOF

echo "Generated from sail-riscv $SAIL_RISCV_REV with Sail $SAIL_REV."

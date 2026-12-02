# Sail's RISC-V Model in Lean

[sail-riscv](https://github.com/riscv/sail-riscv), the official RISC-V model, generated to Lean 4
by [Sail](https://github.com/rems-project/sail) and built on the Lean toolchain of
[pil-lean](https://github.com/hecmas/pil-lean), the formal verification of ZisK, which states its
RISC-V results against it.

The model is generated: `LeanRV64D.lean` and `LeanRV64D/` are what `generate.sh`
copies out of sail-riscv's own Lean target. What this repository
adds is the pins, the toolchain, and the build.

## Pins

| What | Pin | Why |
|---|---|---|
| Lean | `v4.36.0` (`lean-toolchain`) | pil-lean's toolchain |
| Sail | `98019c64` (2026-11-30, development) | its Lean backend splits large types, which Lean needs for sail-riscv's `instruction` (353 constructors) |
| sail-riscv | `a912dcdc` (2026-11-18) | the commit before #2101; see Known issues |
| lean-sail | `e4745c82` (tag `v10`) | the version of Sail's Lean library the pinned Sail emits for |
| Configuration | `rv64d` | sail-riscv's default 64-bit configuration, with every extension it implements |

## Building

```sh
lake build
```

To use the model from another Lake package:

```toml
[[require]]
name = "sail-riscv-zisk-lean"
git = "https://github.com/hecmas/sail-riscv-zisk-lean"
rev = "<commit>"
```

The package must be on the same Lean toolchain.

## Regenerating

Install opam, OCaml's package manager, with the tools Sail and `generate.sh` need, from Homebrew,
apt or your distribution's packages:

```sh
brew install opam gmp z3 pkgconf cmake                 # macOS
sudo apt install opam libgmp-dev z3 pkg-config cmake   # Debian, Ubuntu
```

Then let opam set up OCaml itself:

```sh
opam init --yes
eval $(opam env)
```

Then install Sail at the pinned commit:

```sh
git clone https://github.com/rems-project/sail.git build/sail
git -C build/sail checkout 98019c64957d163355ee27ea542cb5c41e0c5274
(cd build/sail && opam pin --yes --no-action add .)
opam install --yes sail
```

opam builds Sail from that checkout and rebuilds it from there, so keep `build/sail`. A
development build reports the version of the last release (`sail --version`); `opam pin list`
shows the commit with a recent opam (2.5 does; 2.1 and 2.3 print only `#HEAD`, and `generate.sh`
then reads the commit from the checkout).

Then:

```sh
./generate.sh
git diff --stat
```

`generate.sh` checks that Sail is the pinned one, fetches sail-riscv at its pin into
`build/sail-riscv`, runs its `generated_lean_rv64d` target, checks that the lean-sail Sail emits
for is the one `lakefile.toml` requires, and copies the result here.

## Regenerating in Docker

To regenerate without installing any of that, the `Dockerfile` is the same setup on Ubuntu 26.04:
its packages, Lean at `lean-toolchain` and Sail at `generate.sh`'s pin. The repository is mounted,
not copied, so the result lands in this checkout:

```sh
docker build -t sail-riscv-zisk-lean --build-arg UID=$(id -u) --build-arg GID=$(id -g) .
docker run --rm -v "$PWD:/work" sail-riscv-zisk-lean ./generate.sh
git diff --stat
```

`lake build` runs the same way. Rebuild the image after changing either pin.

## Licence

The generated model is a translation of sail-riscv and is under its licence, `LICENCE-sail-riscv`.

# A clean environment for generate.sh and lake build: Ubuntu's packages, Lean at lean-toolchain and
# Sail at generate.sh's pin. The repository is mounted, not copied; see README.md, Regenerating in
# Docker.
#
# Ubuntu 26.04 for its opam: generate.sh reads Sail's commit from `opam pin list`, which the opam
# of 24.04 does not print.
FROM ubuntu:26.04

# the user the container runs as, to own what it writes into the mounted repository
ARG UID=1000
ARG GID=1000

# README.md's `brew install opam gmp z3 pkgconf cmake`, python3 for the profile, and what opam and
# elan build with
ENV DEBIAN_FRONTEND=noninteractive
RUN apt-get update && apt-get install -y --no-install-recommends \
      ca-certificates curl git build-essential m4 unzip rsync \
      opam libgmp-dev zlib1g-dev z3 pkg-config cmake python3 \
    && rm -rf /var/lib/apt/lists/*

RUN (userdel -r ubuntu 2>/dev/null || true) \
    && groupadd -o -g "$GID" dev \
    && useradd -o -m -u "$UID" -g "$GID" -s /bin/bash dev \
    && mkdir -p /work /opt/sail && chown dev:dev /work /opt/sail
USER dev
ENV HOME=/home/dev
WORKDIR /home/dev

# Lean, at the toolchain of lean-toolchain
COPY lean-toolchain /tmp/lean-toolchain
RUN curl -sSfL https://raw.githubusercontent.com/leanprover/elan/master/elan-init.sh \
      | sh -s -- -y --default-toolchain "$(cat /tmp/lean-toolchain)"
ENV PATH=/home/dev/.elan/bin:$PATH

# OCaml; opam's sandbox does not work inside docker build
RUN opam init --yes --disable-sandboxing --no-setup && opam clean -a -c -s --logs

# Sail at generate.sh's pin, as in README.md, but in /opt/sail: build/ belongs to the mounted
# repository
COPY generate.sh /tmp/generate.sh
RUN SAIL_REV="$(sed -n 's/^SAIL_REV=//p' /tmp/generate.sh)" \
    && git clone https://github.com/rems-project/sail.git /opt/sail \
    && git -C /opt/sail checkout "$SAIL_REV" \
    && (cd /opt/sail && opam pin --yes --no-action add .) \
    && opam install --yes sail \
    && opam clean -a -c -s --logs

# generate.sh sets up opam's environment itself; this is for an interactive shell
RUN echo 'eval "$(opam env)"' >> /home/dev/.bashrc

WORKDIR /work
CMD ["bash"]

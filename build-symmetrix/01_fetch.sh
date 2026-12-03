#!/usr/bin/env bash
# Step 1: clone/update LAMMPS and symmetrix at the pinned commits (re-runnable).
set -euo pipefail; . "$(dirname "$0")/env.sh"

fetch() {  # <dir> <repo> <ref>
  [ -d "$1/.git" ] || git clone -q --filter=blob:none "$2" "$1"
  # never clobber local edits, except the CMakeLists.txt hook that 02_patch.sh owns
  local dirty; dirty=$(git -C "$1" status --porcelain -uno | grep -v ' cmake/CMakeLists.txt$' || true)
  [ -z "$dirty" ] || die "$1 has local changes (commit/stash first):"$'\n'"$dirty"
  git -C "$1" fetch -q origin "$3" 2>/dev/null || git -C "$1" fetch -q --tags origin
  git -C "$1" -c advice.detachedHead=false checkout -qf "$3"
  git -C "$1" submodule update -q --init   # top level only; nested kokkos-kernels tpls are unused
  log "$(basename "$1") at $(git -C "$1" describe --tags --always)"
}
mkdir -p "$SRC_ROOT"
fetch "$LAMMPS_DIR"    "$LAMMPS_REPO"    "$LAMMPS_REF"
fetch "$SYMMETRIX_DIR" "$SYMMETRIX_REPO" "$SYMMETRIX_REF"

# libsymmetrix builds kokkos-kernels against LAMMPS' bundled Kokkos: major versions must match
kk=$(sed -n 's/^set(Kokkos_VERSION_MAJOR \([0-9]*\))/\1/p' "$LAMMPS_DIR/lib/kokkos/CMakeLists.txt")
kkk=$(git -C "$SYMMETRIX_DIR/libsymmetrix/external/kokkos-kernels" describe --tags --always)
[ "$kk" = "${kkk%%.*}" ] || die "Kokkos $kk.x (LAMMPS) vs kokkos-kernels $kkk"
log "Kokkos $kk.x / kokkos-kernels $kkk: OK"

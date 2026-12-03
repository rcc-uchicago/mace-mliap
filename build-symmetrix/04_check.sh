#!/usr/bin/env bash
# Step 4: static checks of the installed binary (login node OK, no GPU needed).
set -euo pipefail; . "$(dirname "$0")/env.sh"
LMP=$INSTALL_PREFIX/bin/lmp; [ -x "$LMP" ] || die "$LMP not found; run 03_build.sh"
fail=0; bad() { echo "  FAIL: $*"; fail=1; }

echo "== RUNPATH must not contain the CUDA stub"
for f in "$LMP" "$INSTALL_PREFIX"/lib64/lib{lammps,kokkoskernels}.so; do
  [ -e "$f" ] && readelf -d "$f" | grep -E 'R(UN)?PATH' | grep -q stub && bad "${f##*/}"
done

echo "== libraries must resolve with no modules loaded (libcuda.so.1 comes from the GPU node)"
while read -r m; do bad "$m"; done < <(env -i PATH=/usr/bin:/bin ldd "$LMP" | grep 'not found' | grep -v libcuda.so.1 | sort -u)

echo "== pair styles"   # lmp -h needs libcuda.so.1 only to load; the stub suffices
help=$(LD_LIBRARY_PATH=$BUILD_DIR/cuda-stubs "$LMP" -h 2>&1)
styles=$(sed -n '/^\* Pair styles/,/^\* /p' <<<"$help" | tr -s ' \t' '\n\n')
for s in symmetrix/mace{,/kk,/float32/kk,/mixed/kk}; do grep -qxF -- "$s" <<<"$styles" || bad "pair style $s missing"; done
grep -E '^(LAMMPS version|KOKKOS package (API|precision)|Kokkos library version)' <<<"$help" | sed 's/^/  /' || true

[ $fail = 0 ] || die "static checks failed"
log "static checks passed.

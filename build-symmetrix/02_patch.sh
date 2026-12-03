#!/usr/bin/env bash
# Step 2: hook pair_symmetrix + libsymmetrix into the LAMMPS CMake build.
# Idempotent replacement for pair_symmetrix/install.sh (which appends on every run).
set -euo pipefail; . "$(dirname "$0")/env.sh"
LIB=$SYMMETRIX_DIR/libsymmetrix
[ -d "$LIB" ] && [ -d "$LAMMPS_DIR/.git" ] || die "run 01_fetch.sh first"

for f in "$SYMMETRIX_DIR"/pair_symmetrix/pair_symmetrix_mace*.{h,cpp}; do
  case $f in *_kokkos.*) d=src/KOKKOS;; *) d=src;; esac
  ln -sfn "$f" "$LAMMPS_DIR/$d/"
done
grep -qs pair_symmetrix_mace "$LAMMPS_DIR/.git/info/exclude" \
  || printf '%s\n' 'src/pair_symmetrix_mace.*' 'src/KOKKOS/pair_symmetrix_mace_kokkos.*' >> "$LAMMPS_DIR/.git/info/exclude"

git -C "$LAMMPS_DIR" checkout -q -- cmake/CMakeLists.txt   # pristine, then one managed block
cat >> "$LAMMPS_DIR/cmake/CMakeLists.txt" <<EOB

# >>> symmetrix (managed by mliap-bench/build-symmetrix/02_patch.sh; do not edit) >>>
set(SYMMETRIX_BUILD_SHARED OFF CACHE BOOL "Build symmetrix as shared library" FORCE)
add_subdirectory(${LIB} \${CMAKE_BINARY_DIR}/libsymmetrix)
target_include_directories(lammps PRIVATE ${LIB}/source)
target_link_libraries(lammps PRIVATE symmetrix)
install(TARGETS symmetrix EXPORT LAMMPS_Targets)
# <<< symmetrix <<<
EOB
log "patched LAMMPS tree:"; git -C "$LAMMPS_DIR" status --short

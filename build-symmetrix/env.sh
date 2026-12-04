# Shared configuration for the LAMMPS-KOKKOS + libsymmetrix build workflow.
# Sourced by every step script; override any variable from the environment, e.g.
#   SRC_ROOT=/scratch/me/lmp-symm ./build_all.sh
#
# Pinned sources: to ensure the consistent versions of Kokkos between LAMMPS and Symmetrix (5.1.x).

# ---- where things go ----------------------------------------------------
# Default: <project root>/src/lammps-symmetrix, resolved from this file's location.
PROJECT_ROOT="${PROJECT_ROOT:-$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)}"
SRC_ROOT="${SRC_ROOT:-${PROJECT_ROOT}/src/lammps-symmetrix}"
LAMMPS_DIR="${LAMMPS_DIR:-${SRC_ROOT}/lammps}"
SYMMETRIX_DIR="${SYMMETRIX_DIR:-${SRC_ROOT}/symmetrix}"
BUILD_TAG="${BUILD_TAG:-midway3-a100}"
BUILD_DIR="${BUILD_DIR:-${SRC_ROOT}/build-${BUILD_TAG}}"
INSTALL_PREFIX="${INSTALL_PREFIX:-${SRC_ROOT}/install-${BUILD_TAG}}"
EXTRACT_VENV="${EXTRACT_VENV:-${SRC_ROOT}/venv-extract}"

# ---- pinned sources -------------------------------------------------------
LAMMPS_REPO="${LAMMPS_REPO:-https://github.com/lammps/lammps.git}"
LAMMPS_REF="${LAMMPS_REF:-b54f0e7b0fb0003d6cec2e53c3b222211f4915c0}"       # tag patch_4Jul2026 (bundled Kokkos 5.1.0; CMake reports 5.1.99)
SYMMETRIX_REPO="${SYMMETRIX_REPO:-https://github.com/wcwitt/symmetrix}"
SYMMETRIX_REF="${SYMMETRIX_REF:-11ef2cf9b4801074693080679793f8fab3d4af14}" # main

# ---- toolchain (Midway3) ----------------------------------------
MODULES=(
  rcc/default
  gcc/12.2.0
  mpich/4.1.2+gcc-12.2.0
  ucx-cuda/1.19.0+gcc-12.2.0
  cuda/12.2
  cmake/3.30
  mkl/2023.1
)
GPU_ARCH="${GPU_ARCH:-AMPERE80}"          # A100
# The gpu-partition A100 node (midway3-0294) is a Xeon Gold 6248R (Cascade Lake); login nodes
# are Gold 6346 (Ice Lake). Target Cascade Lake so a login-node build runs on the A100 node.
CPU_KOKKOS_ARCH="${CPU_KOKKOS_ARCH:-SKX}"     # Kokkos has no CLX; SKX = Skylake/Cascade Lake AVX-512
CPU_MARCH="${CPU_MARCH:-cascadelake}"         # also passed to libsymmetrix (SYMMETRIX_ARCH_NATIVE=OFF)
MAKE_JOBS="${MAKE_JOBS:-16}"

# ---- helpers ----------------------------------------------------------------
log()  { printf '[%s] %s\n' "$(date +%H:%M:%S)" "$*"; }
die()  { printf 'ERROR: %s\n' "$*" >&2; exit 1; }

load_modules() {
  if ! type module >/dev/null 2>&1; then
    # non-login shells (sbatch, plain bash) may lack the module function
    for f in /etc/profile.d/modules.sh /usr/share/lmod/lmod/init/bash; do
      [ -f "$f" ] && . "$f" && break
    done
  fi
  type module >/dev/null 2>&1 || die "environment modules not available"
  module purge >/dev/null 2>&1 || true
  local m
  for m in "${MODULES[@]}"; do
    module load "$m" || die "module load $m failed"
  done
  [ -n "${CUDA_HOME:-}" ] || die "CUDA_HOME not set after loading cuda module"
  [ -n "${MKLROOT:-}" ]   || die "MKLROOT not set after loading mkl module"
  export NVCC_WRAPPER_DEFAULT_COMPILER="$(command -v g++)"
}

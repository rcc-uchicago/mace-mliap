#!/usr/bin/env bash
# Step 3: configure, build and install LAMMPS (KOKKOS/CUDA) + libsymmetrix.
#   FRESH=1 ./03_build.sh   # wipe the build dir first
set -euo pipefail; . "$(dirname "$0")/env.sh"
grep -q '>>> symmetrix' "$LAMMPS_DIR/cmake/CMakeLists.txt" || die "run 02_patch.sh first"

# -march=native is disabled for libsymmetrix (SYMMETRIX_ARCH_NATIVE=OFF); everything is built
# for $CPU_MARCH, so the build host only needs to be able to run that ISA (any midway3 login node).
cpu=$(lscpu | sed -n 's/^Model name: *//p')
load_modules
[ "${FRESH:-0}" = 1 ] && rm -rf "$BUILD_DIR"

# Login nodes have no libcuda.so.1: link against the stub, but keep it off RUNPATH.
STUB=$BUILD_DIR/cuda-stubs; mkdir -p "$STUB"
ln -sfn "$CUDA_HOME/targets/x86_64-linux/lib/stubs/libcuda.so" "$STUB/libcuda.so.1"
export LIBRARY_PATH="$STUB:${LIBRARY_PATH:-}"
# Bake gcc-12 libstdc++, MKL and CUDA into RPATH so lmp runs without those modules.
GCC_LIB=$(cd "$(dirname "$(g++ -print-file-name=libstdc++.so)")" && pwd -P)

opts=(
  CMAKE_BUILD_TYPE=Release  CMAKE_INSTALL_PREFIX="$INSTALL_PREFIX"
  CMAKE_INSTALL_RPATH="\$ORIGIN/../lib64;\$ORIGIN/../lib;$GCC_LIB;$MKLROOT/lib/intel64;$CUDA_HOME/lib64"
  CMAKE_INSTALL_RPATH_USE_LINK_PATH=ON
  CMAKE_EXE_LINKER_FLAGS="-Wl,-rpath-link,$STUB"  CMAKE_SHARED_LINKER_FLAGS="-Wl,-rpath-link,$STUB"
  CMAKE_C_COMPILER="$(command -v mpicc)"  CMAKE_CXX_STANDARD=20  CMAKE_CXX_STANDARD_REQUIRED=ON
  CMAKE_CXX_FLAGS="-march=$CPU_MARCH ${EXTRA_CXX_FLAGS:-}"
  BUILD_MPI=ON  BUILD_SHARED_LIBS=ON  BUILD_OMP=ON  BLA_VENDOR=Intel10_64lp_seq
  Kokkos_ENABLE_OPENMP=ON  Kokkos_ARCH_${CPU_KOKKOS_ARCH}=ON  Kokkos_ARCH_${GPU_ARCH}=ON
  Kokkos_ENABLE_AGGRESSIVE_VECTORIZATION=ON
  PKG_MOLECULE=ON  PKG_KSPACE=ON  PKG_EXTRA-PAIR=ON  PKG_EXTRA-DUMP=ON  PKG_ML-IAP=OFF  PKG_ML-MACE=OFF
  SYMMETRIX_KOKKOS=ON  SYMMETRIX_SPHERICART_CUDA=ON  SYMMETRIX_ARCH_NATIVE=OFF
  # only the kokkos-kernels parts symmetrix uses (full ETI OOMs the 8 GiB login cgroup)
  KokkosKernels_ENABLE_TPL_BLAS=ON   # host BLAS = MKL (BLA_VENDOR); not enabled by default in kokkos-kernels 5.1
  KokkosKernels_ENABLE_ALL_COMPONENTS=OFF
  KokkosKernels_ENABLE_COMPONENT_{BLAS,BATCHED}=ON
  KokkosKernels_ENABLE_COMPONENT_{LAPACK,SPARSE,GRAPH,ODE}=OFF
)
# kokkos-cuda preset: PKG_KOKKOS, Kokkos SERIAL+CUDA, nvcc_wrapper, cuFFT
cmake -S "$LAMMPS_DIR/cmake" -B "$BUILD_DIR" -C "$LAMMPS_DIR/cmake/presets/kokkos-cuda.cmake" \
  "${opts[@]/#/-D}" ${EXTRA_CMAKE_ARGS:-}

cache=$BUILD_DIR/CMakeCache.txt   # fail early if the MACE GPU path isn't configured
for kv in Kokkos_ENABLE_CUDA "Kokkos_ARCH_$GPU_ARCH" SYMMETRIX_KOKKOS SYMMETRIX_SPHERICART_CUDA \
          KokkosKernels_ENABLE_TPL_{CUBLAS,BLAS} KokkosKernels_ENABLE_COMPONENT_{BLAS,BATCHED}; do
  grep -qx "$kv:BOOL=ON" "$cache" || die "configure check failed: $kv != ON"
done
grep -q '^BLAS_mkl_core_LIBRARY:FILEPATH=/' "$cache" || die "MKL BLAS not found"

# ~1.5 GB per nvcc job under the per-user cgroup; a few TUs need more, so retry with -j 1
lim=$(cat /sys/fs/cgroup/memory/user.slice/user-$(id -u).slice/memory.limit_in_bytes 2>/dev/null || echo 0)
jobs=$MAKE_JOBS
(( lim > 0 && lim < 1<<50 )) && jobs=$(( j=lim/(3<<29), j<1 ? 1 : (j<jobs ? j : jobs) ))
log "building with -j $jobs"
cmake --build "$BUILD_DIR" -j "$jobs" || { log "retrying with -j 1"; cmake --build "$BUILD_DIR" -j 1; }
cmake --install "$BUILD_DIR"

info=$INSTALL_PREFIX/share/symmetrix-build-info.txt; mkdir -p "${info%/*}"
{ echo "built:     $(date -Is) on $(hostname) ($cpu)"
  echo "lammps:    $(git -C "$LAMMPS_DIR" describe --tags --always --long) $(git -C "$LAMMPS_DIR" rev-parse HEAD)"
  echo "symmetrix: $(git -C "$SYMMETRIX_DIR" rev-parse HEAD) ($SYMMETRIX_REPO)"
  git -C "$SYMMETRIX_DIR" status --short -uno | sed 's/^/  modified:/'
  git -C "$SYMMETRIX_DIR" submodule status | sed 's/^/  submodule:/'
  echo "modules:   $(module -t list 2>&1 | tr '\n' ' ')"
  grep -E '^(CMAKE_CXX_FLAGS|CMAKE_INSTALL_RPATH|Kokkos_ARCH_\w+|KokkosKernels_ENABLE_TPL_\w+|PKG_[A-Z-]+):\w+=' "$cache" \
    | grep -v '=OFF$' | sed 's/^/  cache: /'
} > "$info"
log "installed $INSTALL_PREFIX/bin/lmp (provenance: $info)"

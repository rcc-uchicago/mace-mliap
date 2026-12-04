#!/bin/bash
# Run the 384-atom water MD with the symmetrix build on one A100 and compare against the
# ML-IAP reference log (log.float64.lammps).
#   cd build-symmetrix && sbatch test.gpu.sbatch
#SBATCH --job-name=test-symmetrix
##SBATCH --account=[your-pi-account]   # uncomment, or pass --account=... to sbatch
#SBATCH --partition=gpu
#SBATCH --constraint=a100
#SBATCH --nodes=1
#SBATCH --ntasks=1
#SBATCH --cpus-per-task=4
#SBATCH --gres=gpu:1
#SBATCH --mem=32G
#SBATCH --time=00:30:00
#SBATCH --output=logs/test.gpu.%j.out

set -euo pipefail
HERE="${SLURM_SUBMIT_DIR:-$(cd "$(dirname "$0")" && pwd)}"
. "$HERE/env.sh"
# Runtime environment = the build modules (env.sh) minus cmake: cuda/12.2 is needed on
# LD_LIBRARY_PATH because sphericart JIT-compiles kernels via NVRTC, which dlopens
# libnvrtc-builtins.so.12.2; cmake/3.30 would shadow gcc's libstdc++ with an older one.
load_modules
module unload cmake
module load slurm/current
export OMP_NUM_THREADS=1 OMP_PROC_BIND=spread OMP_PLACES=threads

LMP=${LMP:-$INSTALL_PREFIX/bin/lmp}
ROOT=$(cd "$HERE/.." && pwd)
MODEL=${MODEL:-$ROOT/c-h2o-H-O.json}
REF=${REF:-$ROOT/log.float64.lammps}
OUT=$HERE/logs/test.$SLURM_JOB_ID; mkdir -p "$OUT"; cd "$OUT"
echo "host: $(hostname)  GPU: $(nvidia-smi --query-gpu=name --format=csv,noheader | head -1)"
echo "lmp: $LMP"; echo "model: $MODEL"; echo "ref: $REF"

rc=0
# iterate over the variants of pair symmetrix/mace
for spec in "float64 symmetrix/mace 0.05" "float32 symmetrix/mace/float32 1.0"; do
  read -r tag style tol <<<"$spec"
  log "=== $style (/kk)"

  # LAMMPS command
  "$LMP" -in "$ROOT/in.water.symmetrix" -v model "$MODEL" -v style "$style" \
      -v data "$ROOT/water_384_300K.data" \
      -k on g 1 -sf kk -pk kokkos newton on neigh half -log log.$tag.lammps -screen none \
    || { echo "FAIL: lmp exited $? for $style"; rc=1; continue; }

  grep -A12 '^ *Step' log.$tag.lammps | head -13
  grep -E '^Loop time|Performance:' log.$tag.lammps || true
  python3 "$HERE/compare_thermo.py" "$REF" log.$tag.lammps --steps 0 10 20 --pe-tol "$tol" || rc=1
done
log "done (rc=$rc); logs in $OUT"
exit $rc

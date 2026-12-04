#!/bin/bash
# Build LAMMPS-KOKKOS + libsymmetrix on a caslake (Cascade Lake) compute node.
# Compute nodes may have no internet access, so fetch the sources on a login node first:
#   cd build-symmetrix && ./build_all.sh 1                       # step 1 (fetch) on login node
#   sbatch build.caslake.sbatch                                  # steps 2-3, fresh build dir
#   sbatch --export=ALL,FRESH=0 build.caslake.sbatch             # incremental rebuild
#   ./04_check.sh                                                # step 4 on login node
#SBATCH --job-name=build-symmetrix
#SBATCH --account=[your-pi-account]
#SBATCH --partition=caslake
#SBATCH --nodes=1
#SBATCH --ntasks=1
#SBATCH --cpus-per-task=8
#SBATCH --mem=32G
#SBATCH --time=04:00:00
#SBATCH --output=logs/build.caslake.%j.out

set -euo pipefail
cd "${SLURM_SUBMIT_DIR:-$(dirname "$0")}"
export MAKE_JOBS=${SLURM_CPUS_PER_TASK:-8}
export FRESH=${FRESH:-1}
echo "host: $(hostname)  cpus: $MAKE_JOBS  FRESH=$FRESH"
./build_all.sh 2 3   # 02_patch.sh stops with "run 01_fetch.sh first" if sources are missing

# source setup_env.sh -- environment for the MACE + ML-IAP exercise on Midway3
# needs to set WORKSHOP_DIR to point to the workshop repo checkout
module load openmpi-cuda-aware/4.1.2+cuda-12.2 python/miniforge-24.1.2
MLIAP_ENV=/software/python-miniforge-24.1.2-el8-x86_64/envs/mliap-env   # torch, mace-torch, cuequivariance, lammps
conda activate $MLIAP_ENV 2>/dev/null || source activate $MLIAP_ENV
export PYTHONNOUSERSITE=1      # ignore packages in ~/.local
export OMP_NUM_THREADS=1
export WORKSHOP_SHARED=$WORKSHOP_DIR

# LAMMPS with KOKKOS(CUDA) + ML-IAP + PYTHON; a Kokkos build targets one GPU architecture.
case "$(nvidia-smi --query-gpu=name --format=csv,noheader 2>/dev/null | head -1)" in
  *V100*) export LMP=$MLIAP_ENV/bin/lmp_v100 ;;
  *A100*) export LMP=$MLIAP_ENV/bin/lmp_a100 ;;
  *)      export LMP=none ;;    # login node: fine for setup, LAMMPS runs in the batch job
esac

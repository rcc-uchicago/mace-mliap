# Local notes: UChicago RCC Midway3 (workshop setup)

These facts are specific to this machine. Follow `AGENTS.md` and `.github/` for LAMMPS itself.
This clone is for **running and testing**; do not build LAMMPS here (a KOKKOS + ML-IAP
build takes well over an hour). Use the prebuilt binaries below.

## Environment
- Load everything with `source $WORKSHOP_DIR/setup_env.sh`. It loads the modules
  (openmpi-cuda-aware/4.1.2+cuda-12.2, python/miniforge-24.1.2), activates the
  `mliap-env` conda env (torch, mace-torch, cuequivariance, the `lammps` Python module),
  and sets `$LMP` to the LAMMPS binary that matches the node's GPU.
- `$LMP` is `lmp_a100` or `lmp_v100` (KOKKOS/CUDA + ML-IAP + PYTHON).
  On a login node `$LMP` is `none`.
- `$WORKSHOP_SHARED` holds the workshop inputs: `c-h2o.model` (a trained MACE model for
  H/C/O, cutoff 6 Å) and `water_384_300K.data` (128 H₂O, equilibrated at 300 K, has velocities).

## Running anything
- Login nodes have **no GPU and no libcuda**: `$LMP` cannot start there. Every LAMMPS run
  goes through `sbatch` on a GPU node. Quick Python checks (`python -c ...`) are fine on the login node.
- Slurm: `--partition=gpu --gres=gpu:1 --constraint="v100|a100" --time=00:10:00 --mem=16G`,
  `--account=<WORKSHOP_ACCOUNT>` (and `--reservation=<WORKSHOP_RESERVATION>` if given).
  Keep jobs to 1 GPU and ≤ 10 min. Check with `squeue --me`; cancel with `scancel <id>`.
- Every job script must `source $WORKSHOP_DIR/setup_env.sh` before calling `$LMP`.

## ML-IAP specifics
- KOKKOS ML-IAP needs these flags: `-k on g 1 -sf kk -pk kokkos neigh half newton on`.
  MACE models through `pair_style mliap unified` **only** work with them.
- Plain (non-KOKKOS) `pair_style mliap unified` works for simple Python models (it runs on
  the CPU), which is handy for validating a new model against a native pair style.
- MACE → ML-IAP conversion: `python -m mace.cli.create_lammps_model <model> --format mliap
  --dtype float64` writes `<model>-mliap_lammps.pt`. **Run it inside the GPU job**:
  cuequivariance picks its CUDA kernels at conversion time; a file converted on a login
  node runs ~25x slower.
- Water with this model: `timestep 0.0005` (0.5 fs, O-H bonds are not constrained),
  `pair_coeff * * H O`.
- A Python ML-IAP model is pickled; `lmp` must be able to import the module that defines
  its class, so put that directory on `PYTHONPATH` in the job script.
- Python ML-IAP model conventions (see `python/lammps/mliap/mliap_unified_lj.py`):
  `data.rij` holds r_j - r_i and every pair appears in both directions; return the full pair
  energy per listed pair via `data.update_pair_energy` and **0.5 * dE/dr * rij/r** via
  `data.update_pair_forces`.

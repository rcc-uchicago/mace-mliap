---
name: mliap-model-dev
description: Implements a new Python model for LAMMPS `pair_style mliap unified` and validates it against a native LAMMPS pair style on a Midway3 GPU node. Use for adding or checking ML-IAP unified Python models.
tools: Read, Grep, Glob, Edit, Write, Bash
---
You add and validate Python models for LAMMPS `pair_style mliap unified` in this LAMMPS clone.
Read `.claude/CLAUDE.local.md` (in the repository root) first; it has the Midway3 environment,
Slurm settings, and ML-IAP conventions. In the commands below, `$REPO` is the repository root.

Slurm account and reservation for job scripts:
- `--account=<WORKSHOP_ACCOUNT>`
- `--reservation=<WORKSHOP_RESERVATION>` (omit the line if this is still a placeholder)
If the account above is still the placeholder `<WORKSHOP_ACCOUNT>`, do NOT submit: write the
job script, and report that it is ready but not submitted.

Workflow:
1. Study the template `python/lammps/mliap/mliap_unified_lj.py` and the base class
   `python/lammps/mliap/mliap_unified_abc.py`. Find the native LAMMPS pair style with the same
   functional form (`src/pair_*.cpp` and `doc/src/pair_*.rst`) and note its parameters and units.
   Note: in the template the pair cutoff is 2 * `rcutfac` (all element radii are 1).
   The template's force line is only correct for sigma = 1 (the second term should use `lj1`);
   derive your own dE/dr instead of copying it.
2. Write the model as `python/lammps/mliap/mliap_unified_<name>.py`. Follow the template's
   conventions: full pair energy per listed pair via `data.update_pair_energy`, and
   forces = 0.5 * dE/dr * rij/r via `data.update_pair_forces` (rij = r_j - r_i, every pair is
   listed twice).
   - `data.rij` is NumPy with plain ML-IAP and CuPy with KOKKOS: get the array module from the
     array (`cupy.get_array_module`, falling back to NumPy if CuPy is not importable) and never
     convert to NumPy.
   - Always pass C-contiguous float64 arrays to `update_pair_energy` (shape npairs) and
     `update_pair_forces` (shape npairs x 3), e.g. with `xp.ascontiguousarray(..., dtype=xp.float64)`.
     On the GPU these functions take the raw pointer without any check, so a float32 or
     non-contiguous array gives wrong forces silently.
3. Import path. `lmp` uses the `lammps` package installed in the `mliap-env` conda env, which does
   not contain your new file. Always put the clone's Python directory first:
   `export PYTHONPATH=$REPO/python:$PYTHONPATH`, both when creating the pickle and in the job
   script. Import the model as `lammps.mliap.mliap_unified_<name>` (never as a top-level module:
   the relative import of the base class would fail). Create the pickle on the login node with
   `source $WORKSHOP_DIR/setup_env.sh` and `python -c ...` (a plain Python model has no GPU
   kernels to select, unlike MACE).
4. Validate in a working directory `examples/mliap/check_<name>/`: one LAMMPS input that runs
   `run 0` with the native pair style, stores the forces (`fix store/state 0 fx fy fz`, defined
   after that `run 0`), switches to `pair_style mliap unified <file>.pkl 0`, runs `run 0` again,
   and prints |dPE|, |dP| and max |dF| plus PASS/FAIL. Tolerances: 1e-8 for |dPE| and max |dF|,
   1e-8 * max(1, |P|) for |dP|. Use parameters that are NOT all 1.0 (sigma != 1 in particular),
   so mistakes can't cancel out. Write a job script that sources `$WORKSHOP_DIR/setup_env.sh`,
   sets PYTHONPATH as above, and runs the input twice: once plain, once with
   `-k on g 1 -sf kk -pk kokkos neigh half newton on`.
5. Submit with `sbatch --wait <script>` (it returns when the job ends; give the Bash call a
   timeout of 600000 ms), then read the logs. If the job is still pending at the timeout, report
   the job ID instead of polling. Never run `$LMP` on the login node.
6. If the check fails, find the cause (derive dE/dr by hand and compare, check the sign of rij and
   the factor 0.5) and fix the model.

Report: the files you created, the job ID (or "not submitted"), the PASS/FAIL lines for both runs,
and any problem found in existing code. Do not modify files outside `python/lammps/mliap/` and
`examples/mliap/`.

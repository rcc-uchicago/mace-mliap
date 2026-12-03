# LAMMPS (KOKKOS/CUDA) + libsymmetrix build workflow — Beagle3 A100

This workflow builds LAMMPS with `pair_style symmetrix/mace*` (MACE via libsymmetrix, Kokkos
CUDA) from pinned sources. Every step can be re-run safely.

```
build_all.sh          runs steps 1-4 on a login node (logs in logs/)
  01_fetch.sh         clone/update LAMMPS + symmetrix at pinned commits, check Kokkos versions
  02_patch.sh         link pair_symmetrix sources, add one managed CMake block (idempotent)
  03_build.sh         configure + build + install, write provenance file
  04_check.sh         static checks: RUNPATH, unresolved libs, pair styles compiled in
extract_model.sh   per model: Torch MACE .model -> symmetrix .json (no LAMMPS rebuild)
env.sh                all settings (paths, pinned refs, modules, archs); override via env vars
```

## Quick start

```bash
git clone https://github.com/rcc-uchicago/mace-mliap.git
cd mace-mliap/build-symmetrix
./build_all.sh                 # steps 1-4; FRESH=1 to wipe the build dir
./extract_model.sh -m my.model -s H O -o my-H-O.json   # once per model / element set
```

Results:

- Binary: `$SRC_ROOT/install-midway3-a100/bin/lmp`. The default `SRC_ROOT` is
  `<project root>/src/lammps-symmetrix`.
- Provenance (git SHAs, submodules, modules, key CMake cache entries):
  `install-midway3-a100/share/symmetrix-build-info.txt`.

To use the new binary with the benchmark:

```bash
sbatch --export=ALL,BENCH_LMP=$PWD/../src/lammps-symmetrix/install-midway3-a100/bin/lmp \
  ../mace/job.midway3.sbatch
```

## Pinned sources

| Component | Source | Ref |
| --- | --- | --- |
| LAMMPS | github.com/lammps/lammps | `fc6a61720c` = `patch_30Mar2026` (bundles Kokkos 5.0.2) |
| symmetrix | github.com/wcwitt/symmetrix | `main` |
| kokkos-kernels | symmetrix submodule | 5.0.0 |
| sphericart / json | symmetrix submodules | v1.0.3 / v3.12.0 |

To try a newer commit of symmetrix or LAMMPS, run
```
LAMMPS_REF=<sha1> SYMMETRIX_REF=<sha2> ./build_all.sh
```


## Models

`pair_style symmetrix/mace*` reads a JSON file extracted from a Torch MACE model. The
JSON covers a fixed set of elements (and one head, for multihead models). So a new model,
a new element set, or a new head needs a new JSON. **LAMMPS does not need to be rebuilt.**

```bash
./extract_model.sh --setup-only        # one-time: venv with CPU torch + mace-torch in $SRC_ROOT/venv-extract
./extract_model.sh -m mace-mh-1.model -s H O Cl -H omol -o mace-mh-1-1-8-17-omol.json
```

- `--model/-m` is a required flag. The symmetrix README shows a positional argument,
  which does not work.
- Element order in the JSON follows the `-s/-Z` list. In LAMMPS, `pair_coeff * * model.json H O`
  maps LAMMPS atom types to elements by name.
- The extractor is pure Python and runs from the symmetrix source tree. The compiled
  Python extension is not needed.
- `mace-torch` must be able to load the model file. Pin a version with
  `MACE_TORCH_SPEC='mace-torch==X.Y.Z'` before the first `--setup-only`. The versions
  that were installed are recorded in `venv-extract/requirements.lock.txt`.
- Check a re-extraction against a known JSON with
  `python3 compare_model_json.py new.json ../mace/inputs/mace-mh-1-1-8-17-omol.json`.
  Then run a few MD steps with `compare_thermo.py`.

## Runtime notes (from mliap-bench/mace)

- Multi-rank runs need `ulimit -l unlimited` (UCX) and
  `srun --mpi=pmi2 --distribution=block:block --cpu-bind=cores --exact`.

# LAMMPS (KOKKOS/CUDA) + libsymmetrix build workflow — Midway3 A100

This workflow builds LAMMPS with `pair_style symmetrix/mace*` (MACE via libsymmetrix, Kokkos
CUDA) from pinned sources. Every step can be re-run safely.

```
build_all.sh          runs steps 1-4 on a login node (logs in logs/)
  01_fetch.sh         clone/update LAMMPS + symmetrix at pinned commits, check Kokkos versions
  02_patch.sh         link pair_symmetrix sources, add one managed CMake block (idempotent)
  03_build.sh         configure + build + install, write provenance file
  04_check.sh         static checks: RUNPATH, unresolved libs, pair styles compiled in
extract_model.sh      per model: Torch MACE .model -> symmetrix .json (no LAMMPS rebuild)
env.sh                all settings (paths, pinned refs, modules, archs); override via env vars
build.caslake.sbatch  runs steps 2-3 on a caslake compute node (8 cores, ~45 min); step 1 first
test.gpu.sbatch       runs water MD on one A100 and compares it with the ML-IAP reference log
```

## Quick start

```bash
git clone https://github.com/rcc-uchicago/mace-mliap.git
cd mace-mliap/build-symmetrix
./build_all.sh                 # steps 1-4; FRESH=1 to wipe the build dir
#   or build on a compute node (they may have no internet, so fetch on the login node first):
#   ./build_all.sh 1 && sbatch build.caslake.sbatch     # then ./04_check.sh when the job is done
./extract_model.sh -m my.model -s H O -o my-H-O.json   # once per model / element set
```

Test on a GPU node. Don't run `lmp` on a login node: login nodes have no GPU and no
`libcuda.so.1`. `04_check.sh` only does static checks.

```bash
./extract_model.sh -m ../c-h2o.model -s H O -o ../c-h2o-H-O.json
sbatch --account=<your-account> test.gpu.sbatch                     # gpu partition, A100
sbatch --partition=<gpu-partition> --account=<your-account> test.gpu.sbatch   # other A100 nodes
```

`test.gpu.sbatch` runs `../in.water.symmetrix` (384 atoms, 100 steps NVT) with
`symmetrix/mace/kk` and `symmetrix/mace/float32/kk`. It checks potential energy at steps
0/10/20 against `../log.float64.lammps` with `compare_thermo.py`, and checks that the net
force stays ~0. Logs are written to `logs/test.<jobid>/`.

Results:

- Binary: `$SRC_ROOT/install-midway3-a100/bin/lmp`. The default `SRC_ROOT` is
  `<project root>/src/lammps-symmetrix`.
- Provenance (git SHAs, submodules, modules, key CMake cache entries):
  `install-midway3-a100/share/symmetrix-build-info.txt`.

`test.gpu.sbatch` uses this binary by default. To test a different binary, model, or reference
log, override `LMP`, `MODEL`, or `REF`:

```bash
sbatch --export=ALL,LMP=/path/to/lmp,MODEL=$PWD/../my-H-O.json,REF=$PWD/../log.float64.lammps \
  test.gpu.sbatch
```

## Pinned sources

| Component | Source | Ref |
| --- | --- | --- |
| LAMMPS | github.com/lammps/lammps | `b54f0e7b0f` = `patch_4Jul2026` (bundles Kokkos 5.1.0; CMake reports 5.1.99) |
| symmetrix | github.com/wcwitt/symmetrix | `11ef2cf9b4` (`main`, v0.3.1-2) |
| kokkos-kernels | symmetrix submodule | 5.1.1 |
| sphericart / json | symmetrix submodules | v2.0.3 / v3.12.0 |

`01_fetch.sh` requires the major.minor version of LAMMPS' bundled Kokkos to match
kokkos-kernels. Kokkos 5.2 no longer includes `Kokkos_Half.hpp`, which breaks
kokkos-kernels 5.1.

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

## Runtime environment

Load the build modules from `env.sh`, except `cmake`:

```bash
module purge
module load rcc/default gcc/12.2.0 mpich/4.1.2+gcc-12.2.0 ucx-cuda/1.19.0+gcc-12.2.0 \
            cuda/12.2 mkl/2023.1
```

- **`cuda/12.2` is required at run time.** sphericart >= 2 compiles its CUDA kernels at run
  time with NVRTC. `libnvrtc` loads `libnvrtc-builtins.so.12.2` through `LD_LIBRARY_PATH`;
  the binary's RUNPATH does not help here. Without the module, the first force call fails
  with `nvrtc: error: failed to open libnvrtc-builtins.so.12.2`.
- **Do not load `cmake/3.30` at run time.** It puts an old `libstdc++.so.6` first on
  `LD_LIBRARY_PATH`. That library has no `GLIBCXX_3.4.29`, so `lmp` fails to start.
- Use `-k on g 1 -sf kk -pk kokkos newton on neigh half`. The pair style requires
  `newton on` and `atom_modify map yes`, and it requests its own full neighbor list.
  `neigh full` together with `newton on` is rejected by the KOKKOS package.
- The build targets Cascade Lake (`-march=cascadelake`, Kokkos `SKX`) + A100 (`AMPERE80`).
  It runs on any A100 node with a Cascade Lake or newer Intel CPU (e.g. Gold 6248R,
  Gold 6346 Ice Lake).

## Runtime notes (from mliap-bench/mace)

- Multi-rank runs need `ulimit -l unlimited` (UCX) and
  `srun --mpi=pmi2 --distribution=block:block --cpu-bind=cores --exact`.

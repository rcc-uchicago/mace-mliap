#!/usr/bin/env bash
# Step 6 (per model): convert a Torch MACE model to the symmetrix JSON that
# pair_style symmetrix/mace* reads. Needed once per (model, element set, head);
# no LAMMPS rebuild is required for a new model.
#
#   ./06_extract_model.sh --setup-only                       # just create the venv
#   ./06_extract_model.sh -m mace-mh-1.model -s H O Cl -H omol -o mace-mh-1-1-8-17-omol.json
#
# Arguments after the script name go straight to symmetrix_extract_mace:
#   -m/--model FILE  (required)   -s SYM.. | -Z NUM..   -H/--head NAME   -o/--output FILE
# Note: --model is a required *flag*; the symmetrix README's positional form is wrong.
#
# The extractor is pure Python (torch, e3nn, mace-torch, ase, scipy, matplotlib);
# it does not need the compiled symmetrix extension, so it runs from the
# symmetrix source tree via PYTHONPATH on CPU. Use a mace-torch version that can
# load your model: MACE_TORCH_SPEC='mace-torch==0.3.14' ./06_extract_model.sh ...
set -euo pipefail
. "$(dirname "${BASH_SOURCE[0]}")/env.sh"

PY_MODULE="${PY_MODULE:-python/3.11.9}"
MACE_TORCH_SPEC="${MACE_TORCH_SPEC:-mace-torch}"
TORCH_INDEX="${TORCH_INDEX:-https://download.pytorch.org/whl/cpu}"
SYM_PY="$SYMMETRIX_DIR/symmetrix/source"
[ -f "$SYM_PY/symmetrix/extract_mace_data.py" ] || die "symmetrix sources missing; run 01_fetch.sh"

if [ ! -x "$EXTRACT_VENV/bin/python" ]; then
  type module >/dev/null 2>&1 || . /etc/profile.d/modules.sh
  module load "$PY_MODULE" || die "module load $PY_MODULE failed"
  log "creating venv $EXTRACT_VENV ($(python3 --version))"
  python3 -m venv "$EXTRACT_VENV"
  "$EXTRACT_VENV/bin/pip" install -q --upgrade pip
  "$EXTRACT_VENV/bin/pip" install -q torch --index-url "$TORCH_INDEX"
  "$EXTRACT_VENV/bin/pip" install -q "$MACE_TORCH_SPEC" ase scipy matplotlib
  "$EXTRACT_VENV/bin/pip" freeze > "$EXTRACT_VENV/requirements.lock.txt"
  log "venv ready; package versions in $EXTRACT_VENV/requirements.lock.txt"
fi
[ "${1:-}" = "--setup-only" ] && exit 0
[ $# -gt 0 ] || die "usage: $0 -m MODEL (-s SYMBOLS.. | -Z NUMBERS..) [-H HEAD] [-o OUT.json]"

export MPLBACKEND=Agg
PYTHONPATH="$SYM_PY${PYTHONPATH:+:$PYTHONPATH}" \
  "$EXTRACT_VENV/bin/python" -m symmetrix.cli.extract_mace "$@"

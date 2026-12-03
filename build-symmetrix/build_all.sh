#!/usr/bin/env bash
# Run steps 1-4 (fetch, patch, build, static check) on a login node.
# Every step is safe to re-run.
#   ./build_all.sh                 # full pipeline
#   FRESH=1 ./build_all.sh         # wipe the build dir first
#   ./build_all.sh 3 4             # only selected steps
set -euo pipefail
WF="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
. "$WF/env.sh"

steps=("$@"); [ ${#steps[@]} -gt 0 ] || steps=(1 2 3 4)
mkdir -p "$WF/logs"
for s in "${steps[@]}"; do
  script=$(ls "$WF"/0"$s"_*.sh 2>/dev/null | head -1)
  [ -n "$script" ] || die "no script for step $s"
  logf="$WF/logs/$(basename "$script" .sh).$(date +%Y%m%d-%H%M%S).log"
  log "step $s: $(basename "$script")  (log: $logf)"
  bash "$script" 2>&1 | tee "$logf" || die "step $s failed; see $logf"
done
log "done."

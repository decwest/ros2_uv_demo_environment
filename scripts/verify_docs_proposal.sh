#!/usr/bin/env bash
# Check the commands proposed for the "Installing via a virtual environment"
# section of the ROS 2 documentation.
#
# Each combination of procedure (current page, current page plus PYTHONPATH,
# current page plus --system-site-packages, proposed virtualenv tab, proposed
# uv tab), workspace (Python only, with a message package) and build mode
# (regular, --symlink-install) runs in its own fresh container with network
# access, because the procedures install packages from apt and PyPI.
#
# Usage: verify_docs_proposal.sh [jazzy] [lyrical] [rolling]   (default: all three)
#   JOBS=4  number of containers to run in parallel
# Requires the demo images: ./scripts/demo.sh build <distro>
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
if (($# == 0)); then set -- jazzy lyrical rolling; fi
for distro in "$@"; do
  case "$distro" in jazzy|lyrical|rolling) ;; *) printf 'Unknown ROS distro: %s\n' "$distro" >&2; exit 2 ;; esac
  docker image inspect "ros2-uv-demo:$distro" >/dev/null 2>&1 || {
    printf 'Image ros2-uv-demo:%s not found. Run: ./scripts/demo.sh build %s\n' "$distro" "$distro" >&2
    exit 2
  }
done

run_id="$(date -u +%Y%m%dT%H%M%SZ)-${RANDOM}"
OUTPUT_DIR="$ROOT_DIR/output/docs-proposal/$run_id"
mkdir -p "$OUTPUT_DIR"
export ROOT_DIR OUTPUT_DIR

run_case() {  # distro procedure workspace mode
  local out="$OUTPUT_DIR/$1/$2-$3-$4"
  mkdir -p "$out"
  docker run --rm --entrypoint bash \
    --mount "type=bind,src=$ROOT_DIR,dst=/src,readonly" \
    --mount "type=bind,src=$out,dst=/output" \
    "ros2-uv-demo:$1" /src/scripts/docs_proposal_case.sh "$2" "$3" "$4" > "$out/container.log" 2>&1 || true
  if [[ -f "$out/result.txt" ]]; then
    cat "$out/result.txt"
  else
    printf 'RESULT|%s|%s|%s|%s|ERROR|no result; see %s\n' "$1" "$2" "$3" "$4" "$out/container.log"
  fi
}
export -f run_case

for distro in "$@"; do
  for procedure in current pythonpath site-packages-only virtualenv uv; do
    for workspace in py msgs; do
      for mode in install symlink; do
        printf '%s %s %s %s\n' "$distro" "$procedure" "$workspace" "$mode"
      done
    done
  done
done | xargs -P "${JOBS:-4}" -L 1 bash -c 'run_case "$@"' _ | tee "$OUTPUT_DIR/results.txt"

# Summarize: one table per distro, one row per procedure and workspace.
report="$OUTPUT_DIR/report.md"
{
  printf '# Documentation proposal check\n\n'
  printf 'uv: %s\n\n' "$(docker run --rm --entrypoint uv "ros2-uv-demo:$1" --version)"
  for distro in "$@"; do
    printf '## %s\n\n| Procedure | Workspace | colcon build | colcon build --symlink-install |\n| --- | --- | --- | --- |\n' "$distro"
    for procedure in current pythonpath site-packages-only virtualenv uv; do
      for workspace in py msgs; do
        cells=()
        for mode in install symlink; do
          cells+=("$(awk -F'|' -v d="$distro" -v p="$procedure" -v w="$workspace" -v m="$mode" \
            '$2==d && $3==p && $4==w && $5==m {print $6}' "$OUTPUT_DIR/results.txt")")
        done
        printf '| %s | %s | %s | %s |\n' "$procedure" "$workspace" "${cells[0]:-MISSING}" "${cells[1]:-MISSING}"
      done
    done
    printf '\n'
  done
  printf 'PASS: the build succeeded and the node imported pyserial from the virtual environment,\n'
  printf 'both in the shell that built the workspace and in a new shell without the venv activated.\n'
  printf 'Details of each case are in results.txt and in the per-case directories.\n'
} > "$report"
cat "$report"
printf 'Results: %s\n' "$OUTPUT_DIR"

# The proposed procedures must pass. The others are for comparison.
if awk -F'|' '($3=="virtualenv" || $3=="uv") && $6!="PASS" {bad=1} END {exit !bad}' "$OUTPUT_DIR/results.txt"; then
  printf 'A proposed procedure did not pass.\n' >&2
  exit 1
fi

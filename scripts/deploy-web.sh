#!/usr/bin/env bash
set -euo pipefail

# Local helper to rebuild the single-threaded Godot 4.8 WebGL2 export
# into build/web/ (requires Godot 4.8 CLI + 4.8.stable web export templates).

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_DIR="$(cd "${SCRIPT_DIR}/.." && pwd)"
OUT_DIR="${1:-${PROJECT_DIR}/build/web}"
GODOT_BIN="${GODOT_BIN:-godot}"

mkdir -p "${OUT_DIR}"
"${GODOT_BIN}" --headless --path "${PROJECT_DIR}" --import
"${GODOT_BIN}" --headless --path "${PROJECT_DIR}" --export-release "Web" "${OUT_DIR}/index.html"
touch "${OUT_DIR}/.nojekyll"
echo "Web build exported to ${OUT_DIR}"

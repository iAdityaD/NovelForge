#!/usr/bin/env bash
# Copies the built engine bundle into the Flutter app's assets.
# Run `cd engine && npm run build` first (or pass --build).
set -euo pipefail

root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
bundle="$root/engine/dist/engine.js"
target_dir="$root/app/assets/engine"

if [[ "${1:-}" == "--build" ]]; then
  (cd "$root/engine" && npm run build)
fi

if [[ ! -f "$bundle" ]]; then
  echo "error: $bundle not found. Run 'cd engine && npm run build' first." >&2
  exit 1
fi

mkdir -p "$target_dir"
cp "$bundle" "$target_dir/engine.js"
echo "Copied engine.js ($(wc -c < "$bundle") bytes) to app/assets/engine/"

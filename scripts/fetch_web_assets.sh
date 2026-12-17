#!/usr/bin/env bash
# Downloads the SQLite WebAssembly build and drift's web worker that the web
# version of the app needs for its database (DECISIONS.md D32). The versions
# must match sqlite3 and drift in app/pubspec.lock.
set -euo pipefail
cd "$(dirname "$0")/../app/web"
SQLITE3_VERSION=3.9.2
DRIFT_VERSION=2.35.4
curl -fsSL -o sqlite3.wasm \
  "https://github.com/simolus3/sqlite3.dart/releases/download/sqlite3-${SQLITE3_VERSION}/sqlite3.wasm"
curl -fsSL -o drift_worker.js \
  "https://github.com/simolus3/drift/releases/download/drift-${DRIFT_VERSION}/drift_worker.js"
echo "Fetched sqlite3.wasm ${SQLITE3_VERSION} and drift_worker.js ${DRIFT_VERSION}"

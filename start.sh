#!/usr/bin/env bash
set -euo pipefail

PROJECT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
cd "$PROJECT_DIR"
PORT="${PORT:-3000}"
export PORT

# This project is plain static HTML with no package manifest or build step.
# Its deployable static directory is the project root, so source and output stay together.
METADATA_DIR="${OPENCODE_WEB_DIR:-/home/runner/work/_temp/omgithub-web}"
/usr/bin/time -p mkdir -p "$METADATA_DIR"
/usr/bin/time -p node -e 'const fs=require("node:fs"); const path=require("node:path"); const project=path.resolve(process.argv[1]); fs.writeFileSync(process.argv[2], JSON.stringify({project,directory:project})+"\n")' "$PROJECT_DIR" "$METADATA_DIR/deployment-output.json"

# default-start serves the static directory in the foreground and refreshes its deployment metadata.
/usr/bin/time -p node "${RUNTIME_DIR:?}/scripts/default-start.mjs" "$PROJECT_DIR"

#!/usr/bin/env bash
# Regenerate data/*.json (and the parity fixture) from the web version. Requires ../gambit-td with node_modules.
set -e
HERE="$(cd "$(dirname "$0")" && pwd)"; WEB="${WEB:-$HERE/../../../gambit-td}"
cd "$WEB"
npx rolldown "$HERE/export_data.ts" --platform node --format esm -o /tmp/gs_export_data.mjs >/dev/null
node /tmp/gs_export_data.mjs "$HERE/../../data"
if [ -f "$HERE/parity_fixture.ts" ]; then
  npx rolldown "$HERE/parity_fixture.ts" --platform node --format esm -o /tmp/gs_parity.mjs >/dev/null
  node /tmp/gs_parity.mjs "$HERE/../../tests/fixtures"
fi

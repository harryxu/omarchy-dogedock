#!/usr/bin/env bash
set -euo pipefail

cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.."

node tests/dock_model.test.js
node tests/extension_settings_model.test.js
node tests/icon_geometry.test.js
/usr/bin/python tests/test_file_drop.py
if [[ -z "${XDG_RUNTIME_DIR:-}" ]]; then
  runtime_dir=$(mktemp -d)
  trap 'rm -rf -- "$runtime_dir"' EXIT
  XDG_RUNTIME_DIR="$runtime_dir" /usr/bin/python -m unittest discover -s extensions/modifier-keys -t extensions/modifier-keys
else
  /usr/bin/python -m unittest discover -s extensions/modifier-keys -t extensions/modifier-keys
fi
/usr/bin/python tests/run_extensions.py
omarchy plugin validate .

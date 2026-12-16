#!/bin/sh

# Renders the mirrord-operator chart with default values into a single multi-document YAML
# manifest, published as a release asset next to the packaged chart, and checks it.
# `render_default_manifest.py` explains what it does.
#
# Usage: render_default_manifest.sh <output-file>

exec python3 "$(dirname "$0")/render_default_manifest.py" "${1:?usage: $0 <output-file>}"

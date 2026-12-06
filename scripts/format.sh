#!/bin/sh
# Formats the Swift sources with swift-format (part of the Swift toolchain), using .swift-format.
#   scripts/format.sh           reformat the files in place
#   scripts/format.sh --check   change nothing; fail if any file is misformatted (CI runs this)
set -eu
cd "$(dirname "$0")/.."
PATHS="Package.swift Sources Tests scripts"

# shellcheck disable=SC2086
case "${1:-}" in
"")
    exec swift format format --in-place --parallel --recursive $PATHS
    ;;
--check)
    exec swift format lint --strict --parallel --recursive $PATHS
    ;;
*)
    echo "usage: scripts/format.sh [--check]" >&2
    exit 2
    ;;
esac

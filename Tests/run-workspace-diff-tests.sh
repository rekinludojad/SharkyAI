#!/bin/bash
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
TMP_DIR="$(mktemp -d)"
trap 'rm -rf "$TMP_DIR"' EXIT
swiftc "$ROOT/Sharky/Core/Workspace/WorkspaceDiffEngine.swift" "$ROOT/Tests/WorkspaceDiffEngineTests.swift" -o "$TMP_DIR/workspace-diff-tests"
"$TMP_DIR/workspace-diff-tests"

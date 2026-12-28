#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
SUBMODULE="$ROOT/Vendor/Appwright"
PATCH="$ROOT/patches/appwright/preview-driver-after-crash-test.patch"
EXPECTED="1bc4ef31494c67aecc2c69fdc706c04ce4c3247a"
TEST="$SUBMODULE/host/EditRunKit/Tests/EditRunKitTests/Preview/PreviewDriverTests.swift"

if [[ ! -d "$SUBMODULE" ]]; then
  echo "Appwright submodule is missing." >&2
  exit 1
fi

ACTUAL="$(git -C "$SUBMODULE" rev-parse HEAD)"
if [[ "$ACTUAL" != "$EXPECTED" ]]; then
  echo "Refusing to patch unexpected Appwright revision: $ACTUAL" >&2
  exit 1
fi

if grep -Fq 'the reopened build' "$TEST"; then
  echo "Appwright preview test fixture patch is already present."
  exit 0
fi

git -C "$SUBMODULE" apply --check "$PATCH"
git -C "$SUBMODULE" apply "$PATCH"
grep -Fq 'the reopened build' "$TEST"
echo "Applied the downstream Appwright preview test fixture correction."

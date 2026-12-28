#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
SUBMODULE="$ROOT/Vendor/Appwright"
EXPECTED="1bc4ef31494c67aecc2c69fdc706c04ce4c3247a"

if [[ ! -d "$SUBMODULE/.git" && ! -f "$SUBMODULE/.git" ]]; then
  echo "Appwright submodule is missing. Check out the repository with submodules enabled." >&2
  exit 1
fi

ACTUAL="$(git -C "$SUBMODULE" rev-parse HEAD)"
if [[ "$ACTUAL" != "$EXPECTED" ]]; then
  echo "Unexpected Appwright revision: $ACTUAL (expected $EXPECTED)." >&2
  exit 1
fi

for path in LICENSE NOTICE host/project.yml host/EditRunKit/Package.swift host/Sources/App.swift vendor/LiveContainer/PATCHES.md vendor/LiveContainer/LICENSES/LiveContainer-LICENSE third-party-licenses/AgentKit-LICENSE third-party-licenses/LLVM-LICENSE.txt vendor/LiveContainer/LICENSES/OpenSSL-LICENSE.txt vendor/LiveContainer/LICENSES/zsign-LICENSE; do
  if [[ ! -f "$SUBMODULE/$path" ]]; then
    echo "Required Appwright source or notice is missing: $path" >&2
    exit 1
  fi
done

grep -Fq 'path: Vendor/Appwright/host/EditRunKit' "$ROOT/project.yml"
grep -Fq 'product: EditRunKit' "$ROOT/project.yml"
grep -Fq 'product: AgentKit' "$ROOT/project.yml"
grep -Fq 'path: Vendor/Appwright/third-party-licenses' "$ROOT/project.yml"
grep -Fq 'path: Vendor/Appwright/vendor/LiveContainer/LICENSES' "$ROOT/project.yml"
grep -Fq 'Stage Appwright SDK indexes' "$ROOT/project.yml"

STAGED="$(mktemp -d)"
trap 'rm -rf "$STAGED"' EXIT
"$ROOT/scripts/stage-appwright-sdk-indexes.sh" "$STAGED"
for file in iphoneos-27.2.json iphoneos-27.2-testing.json iphoneos-27.3.json iphoneos-27.3-testing.json; do
  cmp "$SUBMODULE/scripts/sdk-index/$file" "$STAGED/SDKIndex/$file"
done

echo "Appwright source pin, license inventory, and bundled SDK indexes verified."

#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
if [[ $# -ne 1 ]]; then
  echo "Usage: stage-appwright-sdk-indexes.sh <app-resources-directory>" >&2
  exit 2
fi
APP_RESOURCES="$1"
SOURCE="$ROOT/Vendor/Appwright/scripts/sdk-index"
DEST="$APP_RESOURCES/SDKIndex"

if [[ ! -d "$SOURCE" ]]; then
  echo "Pinned Appwright SDK index directory is missing: $SOURCE" >&2
  exit 1
fi

mkdir -p "$DEST"
for version in 27.2 27.3; do
  for suffix in "" "-testing"; do
    file="iphoneos-"$version$suffix".json"
    [[ -s "$SOURCE/$file" ]] || {
      echo "Required SDK index is missing or empty: $SOURCE/$file" >&2
      exit 1
    }
    install -m 0644 "$SOURCE/$file" "$DEST/$file"
  done
done

echo "Staged pinned Appwright iOS SDK indexes in $DEST"

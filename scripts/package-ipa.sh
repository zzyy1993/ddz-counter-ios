#!/usr/bin/env bash
set -euo pipefail

SCHEME="${1:-DDZCounter}"
APP="build/Build/Products/Release-iphoneos/${SCHEME}.app"
if [[ ! -d "$APP" ]]; then
  echo "App bundle not found: $APP" >&2
  find build -maxdepth 5 -type d -name "*.app" >&2 || true
  exit 1
fi

rm -rf dist
mkdir -p dist/Payload
cp -R "$APP" dist/Payload/
(
  cd dist
  /usr/bin/zip -qry "${SCHEME}-unsigned.ipa" Payload -x '*.DS_Store'
)
ls -lh "dist/${SCHEME}-unsigned.ipa"

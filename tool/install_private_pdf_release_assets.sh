#!/usr/bin/env bash
set -euo pipefail
# Intentionally limited to the exact static private-PDF assets of a Flutter
# Web build. Package in a fresh temporary directory, then install verified
# files alongside the Flutter-copied bridge and bootstrap.
build="${1:?Flutter Web output directory required}"
test -s "$build/private_pdf/bridge.mjs"
test -s "$build/private_pdf/bootstrap.js"
node tool/private_pdf_asset_integrity.mjs same web/private_pdf/bridge.mjs "$build/private_pdf/bridge.mjs"
node tool/private_pdf_asset_integrity.mjs same web/private_pdf/bootstrap.js "$build/private_pdf/bootstrap.js"
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
bash tool/package_private_pdf_web.sh "$tmp/package"
node tool/private_pdf_asset_integrity.mjs same "$tmp/package/bridge.mjs" "$build/private_pdf/bridge.mjs"
test ! -e "$build/private_pdf/vendor"
mkdir "$build/private_pdf/vendor"
for name in pdf.mjs pdf.worker.mjs LICENSE VERSION; do
  node tool/private_pdf_asset_integrity.mjs copy "$tmp/package/vendor/$name" "$build/private_pdf/vendor/$name"
done
node tool/private_pdf_asset_integrity.mjs copy "$tmp/package/SHA256SUMS" "$build/private_pdf/SHA256SUMS"
node tool/private_pdf_asset_integrity.mjs manifest-verify "$build/private_pdf"

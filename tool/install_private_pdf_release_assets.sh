#!/usr/bin/env bash
set -euo pipefail
# Intentionally limited to the exact static private-PDF assets of a Flutter
# Web build. Package in a fresh temporary directory, then install verified
# files alongside the Flutter-copied bridge and bootstrap.
build="${1:?Flutter Web output directory required}"
test -s "$build/private_pdf/bridge.mjs"
test -s "$build/private_pdf/bootstrap.js"
cmp web/private_pdf/bridge.mjs "$build/private_pdf/bridge.mjs"
cmp web/private_pdf/bootstrap.js "$build/private_pdf/bootstrap.js"
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
bash tool/package_private_pdf_web.sh "$tmp/package"
cmp "$tmp/package/bridge.mjs" "$build/private_pdf/bridge.mjs"
test ! -e "$build/private_pdf/vendor"
mkdir "$build/private_pdf/vendor"
for name in pdf.mjs pdf.worker.mjs LICENSE VERSION; do
  install -m 0644 "$tmp/package/vendor/$name" "$build/private_pdf/vendor/$name"
done
install -m 0644 "$tmp/package/SHA256SUMS" "$build/private_pdf/SHA256SUMS"
(cd "$build/private_pdf" && sha256sum -c SHA256SUMS)

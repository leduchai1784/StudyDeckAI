#!/usr/bin/env bash
set -euo pipefail
# Build-only. Registry integrity and actual tarball bytes must match the pinned
# immutable release. No dependency installation/script or runtime CDN.
version=6.4.299
expected='sha512-AVl138zALtfaAPvADulE0PZThbYzCBS79nL4pOSL/6Sm/4AH5A21BD9VHt97OlCuzJuCpmeZtAtkinisF4Vb1g=='
registry=https://registry.npmjs.org
out="${1:?isolated destination required}"
test ! -e "$out"
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
# Confirm official npm metadata, not a third-party CDN manifest.
actual=$(npm view "pdfjs-dist@$version" dist.integrity --registry="$registry" --json | node -pe 'JSON.parse(require("fs").readFileSync(0,"utf8"))')
test "$actual" = "$expected"
npm pack "pdfjs-dist@$version" --ignore-scripts --registry="$registry" --pack-destination "$tmp" --silent >/dev/null
archive="$tmp/pdfjs-dist-$version.tgz"
test -s "$archive"
actual="$(node tool/private_pdf_asset_integrity.mjs sha512 "$archive")"
test "$actual" = "$expected"
tar -xzf "$archive" --no-same-owner --no-same-permissions -C "$tmp" package/build/pdf.mjs package/build/pdf.worker.mjs package/LICENSE
for f in package/build/pdf.mjs package/build/pdf.worker.mjs package/LICENSE; do
  test -f "$tmp/$f" && test ! -L "$tmp/$f" && test -s "$tmp/$f"
done
mkdir -p "$out/vendor"
node tool/private_pdf_asset_integrity.mjs copy web/private_pdf/bridge.mjs "$out/bridge.mjs"
node tool/private_pdf_asset_integrity.mjs copy "$tmp/package/build/pdf.mjs" "$out/vendor/pdf.mjs"
node tool/private_pdf_asset_integrity.mjs copy "$tmp/package/build/pdf.worker.mjs" "$out/vendor/pdf.worker.mjs"
node tool/private_pdf_asset_integrity.mjs copy "$tmp/package/LICENSE" "$out/vendor/LICENSE"
printf '%s\n' "$version" > "$out/vendor/VERSION"
node tool/private_pdf_asset_integrity.mjs manifest-write "$out"
node tool/private_pdf_asset_integrity.mjs manifest-verify "$out"
echo 'PASS official PDF.js package version and integrity, same-origin assets only'

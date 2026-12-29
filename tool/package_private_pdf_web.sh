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
actual="sha512-$(openssl dgst -sha512 -binary "$archive" | openssl base64 -A)"
test "$actual" = "$expected"
tar -xzf "$archive" --no-same-owner --no-same-permissions -C "$tmp" package/build/pdf.mjs package/build/pdf.worker.mjs package/LICENSE
for f in package/build/pdf.mjs package/build/pdf.worker.mjs package/LICENSE; do
  test -f "$tmp/$f" && test ! -L "$tmp/$f" && test -s "$tmp/$f"
done
mkdir -p "$out/vendor"
install -m 0644 web/private_pdf/bridge.mjs "$out/bridge.mjs"
install -m 0644 "$tmp/package/build/pdf.mjs" "$tmp/package/build/pdf.worker.mjs" "$tmp/package/LICENSE" "$out/vendor/"
printf '%s\n' "$version" > "$out/vendor/VERSION"
(cd "$out" && sha256sum bridge.mjs vendor/pdf.mjs vendor/pdf.worker.mjs vendor/LICENSE vendor/VERSION > SHA256SUMS && sha256sum -c SHA256SUMS)
echo 'PASS official PDF.js package version and integrity, same-origin assets only'

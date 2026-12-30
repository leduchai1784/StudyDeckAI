#!/usr/bin/env bash
# Build-only staging for isolated debug fixture. Never executed at runtime.
set -euo pipefail
out=android/app/src/debug/assets/studydeck_private_pdf
test ! -e "$out"
mkdir -p "$(dirname "$out")"
bash tool/package_private_pdf_web.sh "$out"
node tool/private_pdf_asset_integrity.mjs copy tool/android_private_pdf_index.html "$out/index.html"
node tool/private_pdf_asset_integrity.mjs copy tool/android_private_pdf_controller.mjs "$out/controller.mjs"
node tool/private_pdf_asset_integrity.mjs manifest-verify "$out"
printf 'Android fixture static packaged bytes: '
du -sb "$out" | cut -f1

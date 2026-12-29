#!/usr/bin/env bash
set -euo pipefail
export CI=true FLUTTER_SUPPRESS_ANALYTICS=true
# Match pubspec.lock and verify the SDK revision before running any SDK code.
sdk="$(mktemp -d)/flutter"
git clone --quiet --depth 1 --branch 3.47.0 https://github.com/flutter/flutter.git "$sdk"
test "$(git -C "$sdk" rev-parse HEAD)" = 4cf24164269a5ebf0c16a028a00727d0e77bbb05
export PATH="$sdk/bin:$PATH"
flutter pub get --enforce-lockfile
rag_define="$(bash "$(dirname "${BASH_SOURCE[0]}")/rag_pilot_web_define.sh")"
shared_rag_define="$(bash "$(dirname "${BASH_SOURCE[0]}")/shared_rag_web_define.sh")"
public_examples_define="$(bash "$(dirname "${BASH_SOURCE[0]}")/shared_public_examples_web_define.sh")"
synthesis_define="$(bash "$(dirname "${BASH_SOURCE[0]}")/shared_synthesis_web_define.sh")"
preflight_define="$(bash "$(dirname "${BASH_SOURCE[0]}")/shared_model_preflight_web_define.sh")"
writing_rubric_define="$(bash "$(dirname "${BASH_SOURCE[0]}")/writing_rubric_web_define.sh")"
learning_selector_define="$(bash "$(dirname "${BASH_SOURCE[0]}")/learning_selector_web_define.sh")"
learning_selector_public_define="$(bash "$(dirname "${BASH_SOURCE[0]}")/learning_selector_public_web_define.sh")"
flutter build web --release --no-pub --no-web-resources-cdn --no-wasm-dry-run "$rag_define" "$shared_rag_define" "$public_examples_define" "$synthesis_define" "$preflight_define" "$writing_rubric_define" "$learning_selector_define" "$learning_selector_public_define"
for asset in index.html flutter_bootstrap.js main.dart.js canvaskit/canvaskit.wasm assets/assets/images/app_logo_full.png; do
  test -s "build/web/$asset"
done
if [[ ${VERCEL_GIT_COMMIT_SHA:-} =~ ^[a-f0-9]{40}$ ]]; then
  printf '%s\n' "$VERCEL_GIT_COMMIT_SHA" > build/web/revision.txt
fi

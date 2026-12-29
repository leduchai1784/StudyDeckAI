#!/usr/bin/env bash
set -euo pipefail
# A build-time opt-in is necessary, never sufficient: the canonical Web
# client and dedicated server still enforce the short-lived account capability.
if [[ "${ENABLE_WRITING_RUBRIC:-}" == true &&
      "${VERCEL_ENV:-}" == production &&
      "${VERCEL_TARGET_ENV:-}" == production &&
      "${VERCEL_GIT_REPO_ID:-}" == 1355679284 &&
      "${VERCEL_GIT_COMMIT_REF:-}" == main &&
      "${VERCEL_PROJECT_PRODUCTION_URL:-}" == studydeck-ai-omega.vercel.app ]]; then
  printf '%s\n' '--dart-define=ENABLE_WRITING_RUBRIC=true'
else
  printf '%s\n' '--dart-define=ENABLE_WRITING_RUBRIC=false'
fi

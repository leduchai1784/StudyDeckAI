#!/usr/bin/env bash
set -euo pipefail
if [[ "${VERCEL_ENV:-}" == production &&
      "${VERCEL_TARGET_ENV:-}" == production &&
      "${VERCEL_GIT_REPO_ID:-}" == 1355679284 &&
      "${VERCEL_GIT_COMMIT_REF:-}" == main &&
      "${VERCEL_PROJECT_PRODUCTION_URL:-}" == studydeck-ai-omega.vercel.app ]]; then
  printf '%s\n' '--dart-define=ENABLE_TUTOR_RAG=true'
else
  printf '%s\n' '--dart-define=ENABLE_TUTOR_RAG=false'
fi

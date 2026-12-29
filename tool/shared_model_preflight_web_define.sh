#!/usr/bin/env bash
set -euo pipefail
if [[ "${ENABLE_SHARED_RAG_MODEL_PREFLIGHT:-}" == true &&
      "${ENABLE_SHARED_RAG_RETRIEVAL:-}" == true &&
      "${VERCEL_ENV:-}" == production &&
      "${VERCEL_TARGET_ENV:-}" == production &&
      "${VERCEL_GIT_REPO_ID:-}" == 1355679284 &&
      "${VERCEL_GIT_COMMIT_REF:-}" == main &&
      "${VERCEL_PROJECT_PRODUCTION_URL:-}" == studydeck-ai-omega.vercel.app ]]; then
  printf '%s\n' '--dart-define=ENABLE_SHARED_RAG_MODEL_PREFLIGHT=true'
else
  printf '%s\n' '--dart-define=ENABLE_SHARED_RAG_MODEL_PREFLIGHT=false'
fi

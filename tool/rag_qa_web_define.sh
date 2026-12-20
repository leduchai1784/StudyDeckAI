#!/usr/bin/env bash
# Compile the optional Tutor entry only on the expressly opted-in QA branch.
# Production and ordinary previews must build with the entry hidden.
set -euo pipefail

preview_host="${VERCEL_URL:-}"
production_host="${VERCEL_PROJECT_PRODUCTION_URL:-}"
if [[ "${STUDYDECK_RAG_QA_PREVIEW:-}" == '1' &&
      "${VERCEL_ENV:-}" == 'preview' &&
      "${VERCEL_TARGET_ENV:-}" == 'preview' &&
      "${VERCEL_GIT_REPO_ID:-}" == '1355679284' &&
      "${VERCEL_GIT_COMMIT_REF:-}" == 'feat/tutor-rag-test-accounts' &&
      "$preview_host" =~ ^[a-z0-9][a-z0-9-]{0,62}\.vercel\.app$ &&
      -n "$production_host" &&
      "$preview_host" != "$production_host" &&
      "$preview_host" != 'studydeck-ai-omega.vercel.app' ]]; then
  printf '%s\n' '--dart-define=ENABLE_TUTOR_RAG=true'
else
  printf '%s\n' '--dart-define=ENABLE_TUTOR_RAG=false'
fi

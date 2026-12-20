#!/usr/bin/env bash
set -euo pipefail
repo="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
feature='feat/tutor-rag-test-accounts'
good=(STUDYDECK_RAG_QA_PREVIEW=1 VERCEL_ENV=preview VERCEL_TARGET_ENV=preview
  VERCEL_GIT_REPO_ID=1355679284 VERCEL_GIT_COMMIT_REF="$feature"
  VERCEL_URL=studydeck-ai-qa-fixture.vercel.app
  VERCEL_PROJECT_PRODUCTION_URL=studydeck-ai-omega.vercel.app)
check() {
  local wanted="$1" actual
  shift
  actual="$(env -i PATH="$PATH" "$@" bash "$repo/tool/rag_qa_web_define.sh")"
  if [[ "$actual" != "--dart-define=ENABLE_TUTOR_RAG=$wanted" ]]; then
    printf '%s\n' "RAG preview guard: expected $wanted; got $actual" >&2
    exit 1
  fi
}
check false
check false "${good[@]}" STUDYDECK_RAG_QA_PREVIEW=
check false "${good[@]}" STUDYDECK_RAG_QA_PREVIEW=true
check false "${good[@]}" VERCEL_ENV=production
check false "${good[@]}" VERCEL_ENV=development
check false "${good[@]}" VERCEL_TARGET_ENV=custom
check false "${good[@]}" VERCEL_TARGET_ENV=
check false "${good[@]}" VERCEL_GIT_COMMIT_REF=main
check false "${good[@]}" VERCEL_GIT_COMMIT_REF="${feature}-wrong"
check false "${good[@]}" VERCEL_GIT_REPO_ID=123
check false "${good[@]}" VERCEL_GIT_REPO_ID=
check false "${good[@]}" VERCEL_URL=
check false "${good[@]}" VERCEL_URL=https://studydeck-ai-qa-fixture.vercel.app
check false "${good[@]}" VERCEL_URL=studydeck-ai-qa-fixture.vercel.app.example.test
check false "${good[@]}" VERCEL_URL=studydeck-ai-omega.vercel.app
check false "${good[@]}" VERCEL_PROJECT_PRODUCTION_URL=studydeck-ai-qa-fixture.vercel.app
check false "${good[@]}" VERCEL_PROJECT_PRODUCTION_URL=
check true "${good[@]}"
# Even if external values are present, the build helper cannot output an origin,
# project URL or key override: it outputs exactly the feature bool define.
check true "${good[@]}" SUPABASE_URL=https://invalid.example.test SUPABASE_ANON_KEY=fixture-not-a-key
printf '%s\n' '19 QA preview guards passed'

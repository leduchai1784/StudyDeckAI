# Sourced by vercel_build.sh. Keep RAG off unless this exact Preview is opted in.
rag_preview_configure() {
  rag_preview_defines=()
  case "${STUDYDECK_RAG_PREVIEW:-0}" in
    0) return 0 ;;
    1) ;;
    *) echo 'Invalid STUDYDECK_RAG_PREVIEW flag' >&2; return 1 ;;
  esac
  if [[ ${VERCEL_ENV:-} != preview || ${VERCEL_GIT_COMMIT_REF:-} != staging/rag-tutor-pilot ]]; then
    echo 'RAG build requires the authorized Vercel Preview branch' >&2
    return 1
  fi
  if [[ ! ${STUDYDECK_STAGING_SUPABASE_URL:-} =~ ^https://[a-z0-9]{20}\.supabase\.co$ ||
        ${STUDYDECK_STAGING_SUPABASE_URL:-} == https://sxrbxlsuuqidjrpgzxwb.supabase.co ||
        ! ${STUDYDECK_STAGING_SUPABASE_PUBLISHABLE_KEY:-} =~ ^sb_publishable_[A-Za-z0-9_-]+$ ]]; then
    echo 'RAG requires a separate Supabase staging URL and publishable key' >&2
    return 1
  fi
  rag_preview_defines=(
    "--dart-define=ENABLE_TUTOR_RAG=true"
    "--dart-define=STUDYDECK_STAGING_SUPABASE_URL=$STUDYDECK_STAGING_SUPABASE_URL"
    "--dart-define=STUDYDECK_STAGING_SUPABASE_PUBLISHABLE_KEY=$STUDYDECK_STAGING_SUPABASE_PUBLISHABLE_KEY"
  )
}

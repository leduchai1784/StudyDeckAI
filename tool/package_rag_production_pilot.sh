#!/usr/bin/env bash
# Prepare a reviewable isolated Edge Function source bundle. No network,
# credentials, secret reads, Supabase CLI invocation, deployment or mutation.
set -euo pipefail
root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
if [[ $# != 1 ]]; then
  printf '%s\n' 'Usage: bash tool/package_rag_production_pilot.sh <new-output-directory>' >&2
  exit 2
fi
output="$1"
if [[ -e "$output" || -L "$output" ]]; then
  printf '%s\n' 'Output must be a new directory; refusing overwrite.' >&2
  exit 2
fi
source="$root/tool/rag-qa-isolated/functions/ai-gateway-rag-qa"
target="$output/supabase/functions/ai-gateway-rag-pilot"
mkdir -p "$target"
for file in handler.ts qa_handler.ts tutor_deepseek.ts tutor_rag.ts; do
  cp "$source/$file" "$target/$file"
done
cp "$source/production_entry.ts" "$target/index.ts"
# Hash only the exact deployable source files. Manifest outside function code.
(cd "$target" && sha256sum handler.ts qa_handler.ts tutor_deepseek.ts tutor_rag.ts index.ts) > "$output/SHA256SUMS"
printf '%s\n' "$target"

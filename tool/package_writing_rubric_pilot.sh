#!/usr/bin/env bash
# Source bundle only. No credentials, network, Supabase CLI or deployment.
set -euo pipefail
root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
[[ $# == 1 ]] || { echo 'Specify a new output directory' >&2; exit 2; }
output="$1"
[[ ! -e "$output" && ! -L "$output" ]] || { echo 'Refusing overwrite' >&2; exit 2; }
source="$root/tool/writing-rubric-isolated"
target="$output/supabase/functions/ai-writing-rubric-pilot"
mkdir -p "$target"
cp "$source/handler.ts" "$target/handler.ts"
cp "$source/production_entry.ts" "$target/index.ts"
(cd "$target" && sha256sum handler.ts index.ts) > "$output/SHA256SUMS"
printf '%s\n' "$target"

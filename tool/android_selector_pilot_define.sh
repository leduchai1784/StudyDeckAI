#!/usr/bin/env bash
set -euo pipefail
# No secret is compiled into either normal or pilot APK. The server still
# requires an independently approved, active QA gate and current consent.
if [[ "${GITHUB_EVENT_NAME:-}" == workflow_dispatch &&
      "${GITHUB_REF:-}" == refs/heads/main &&
      "${SELECTOR_OPT_IN:-}" == true &&
      "${EXPECTED_SHA:-}" =~ ^[a-f0-9]{40}$ &&
      "${GITHUB_SHA:-}" == "${EXPECTED_SHA:-}" ]]; then
  printf '%s\n' '--dart-define=ENABLE_LEARNING_ACTION_SELECTOR=true'
else
  printf '%s\n' '--dart-define=ENABLE_LEARNING_ACTION_SELECTOR=false'
fi

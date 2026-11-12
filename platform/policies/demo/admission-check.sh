#!/usr/bin/env bash
# Asks the admission chain of every environment what it thinks of a manifest,
# without creating anything: a server-side dry run goes through Pod Security,
# Gatekeeper and Kyverno exactly like a real apply.
#
#   platform/policies/demo/admission-check.sh <manifest.yaml> [demo]
set -euo pipefail

manifest=${1:?usage: $0 <manifest.yaml> [demo]}
demo=${2:-hello-nkp}

for env in dev staging prod; do
  ns="${demo}-${env}"
  printf '\n\033[1m== %s\033[0m (namespace %s)\n' "$env" "$ns"
  if out=$(kubectl apply --dry-run=server -n "$ns" -f "$manifest" 2>&1); then
    if grep -qi 'warning' <<<"$out"; then
      printf '\033[33mADMITTED, with warnings\033[0m\n'
    else
      printf '\033[32mADMITTED\033[0m\n'
    fi
  else
    printf '\033[31mREJECTED\033[0m\n'
  fi
  sed 's/^/  /' <<<"$out"
done

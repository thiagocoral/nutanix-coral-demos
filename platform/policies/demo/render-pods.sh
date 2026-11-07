#!/usr/bin/env bash
# Renders the two pods for act 5 from pod.yaml.tmpl. Only bash and sed, so it
# runs on a stock macOS laptop. Copy the exact command from the summary of the
# "demo · tampered image" workflow run:
#
#   bash platform/policies/demo/render-pods.sh <signed-image@sha256:...> <tampered-image@sha256:...>
#
# Writes signed-pod.yaml and tampered-pod.yaml to ${TMPDIR:-/tmp}/demo-admission.
set -euo pipefail

signed=${1:?usage: $0 <signed-image-ref> <tampered-image-ref>}
tampered=${2:?usage: $0 <signed-image-ref> <tampered-image-ref>}
template="$(cd "$(dirname "$0")" && pwd)/pod.yaml.tmpl"
out="${TMPDIR:-/tmp}/demo-admission"
mkdir -p "$out"

render() { sed -e "s|__NAME__|$1|" -e "s|__IMAGE__|$2|" "$template" > "$out/$1-pod.yaml"; }
render signed "$signed"
render tampered "$tampered"

cat <<MSG
Rendered:
  $out/signed-pod.yaml
  $out/tampered-pod.yaml
Next:
  bash platform/policies/demo/admission-check.sh $out/signed-pod.yaml
  bash platform/policies/demo/admission-check.sh $out/tampered-pod.yaml
MSG

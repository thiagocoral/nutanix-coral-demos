#!/usr/bin/env bash
# "Someone with registry credentials pushes straight to the registry and skips
# the pipeline." Takes the image dev runs today, changes one label (so the
# digest changes and the pipeline's signature no longer covers it) and pushes
# it to the same repository. Then renders two identical, hardened pods:
#   signed-pod.yaml    the original image   -> admitted everywhere
#   tampered-pod.yaml  the tampered copy    -> dev audit, staging warn, prod reject
#
# Needs crane and yq (brew install crane yq) and a GHCR login allowed to push:
#   gh auth refresh -s write:packages
#   gh auth token | crane auth login ghcr.io -u <github-user> --password-stdin
#
#   platform/policies/demo/tamper-image.sh [demo]
set -euo pipefail

demo=${1:-hello-nkp}
root=$(git rev-parse --show-toplevel)
overlay="$root/demos/$demo/deploy/overlays/dev/kustomization.yaml"
template="$root/platform/policies/demo/pod.yaml.tmpl"
out="${TMPDIR:-/tmp}/demo-admission"
mkdir -p "$out"

image=$(yq '.images[0].newName' "$overlay")
digest=$(yq '.images[0].digest' "$overlay")
[[ "$digest" == sha256:* ]] || { echo "dev overlay has no digest yet - run the pipeline first" >&2; exit 1; }
signed="${image}@${digest}"

echo "original (signed by the pipeline): $signed"
crane mutate "$signed" --platform linux/amd64 \
  --label demos.nutanix.com/tampered=true \
  --tag "${image}:tampered" >/dev/null
tampered="${image}@$(crane digest "${image}:tampered")"
echo "tampered copy (never signed):      $tampered"

render() { sed -e "s|__NAME__|$1|" -e "s|__IMAGE__|$2|" "$template" > "$out/$1-pod.yaml"; }
render signed "$signed"
render tampered "$tampered"

cat <<MSG

Rendered $out/signed-pod.yaml and $out/tampered-pod.yaml. Next:
  platform/policies/demo/admission-check.sh $out/signed-pod.yaml $demo
  platform/policies/demo/admission-check.sh $out/tampered-pod.yaml $demo
MSG

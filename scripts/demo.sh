#!/usr/bin/env bash
# One command to put a demo on any NKP cluster (Starter, Pro or Ultimate), or
# on any other Kubernetes cluster. Needs only kubectl and curl, and runs on the
# bash that ships with macOS. Run it from a copy of this repository (git clone
# or Code -> Download ZIP).
#
#   scripts/demo.sh check                 what the cluster has and what is missing (changes nothing)
#   scripts/demo.sh up [--guardrails]     deploy dev, staging and prod with GitOps (+ G5 guardrails)
#   scripts/demo.sh guardrails            only the guardrails (e.g. demo deployed by NKP Projects CD)
#   scripts/demo.sh status                the environments at a glance: sync, digest, pods
#   scripts/demo.sh sync                  make Flux pull Git now instead of waiting for its interval
#   scripts/demo.sh open                  port-forward to localhost:8081-8083 (when there is no load balancer)
#   scripts/demo.sh down [--guardrails]   remove what `up` created
#
# Options:  --demo <name>   demo under demos/ (default: hello-nkp)
#           --yes           do not ask for confirmation (down)
# Env vars: GITHUB_TOKEN    read-only token, needed only while the repository
#                           or its GHCR packages are private
#           FLUX_VERSION    Flux installed when the cluster has none (default below)
#
# Guide: docs/guides/deploy-on-nkp.md
set -euo pipefail

FLUX_VERSION=${FLUX_VERSION:-v2.10.0}
ROOT=$(cd "$(dirname "$0")/.." && pwd)
GITOPS_NS=demos-gitops
PLATFORM_NS=demos-platform
ENVS="dev staging prod"
FIRST_PORT=8081

# --- output ------------------------------------------------------------------
if [ -t 1 ]; then
  B=$'\033[1m' G=$'\033[32m' Y=$'\033[33m' R=$'\033[31m' D=$'\033[2m' N=$'\033[0m'
else
  B='' G='' Y='' R='' D='' N=''
fi
step() { printf '\n%s==> %s%s\n' "$B" "$*" "$N"; }
ok() { printf '  %s✔%s %s\n' "$G" "$N" "$*"; }
warn() { printf '  %s!%s %s\n' "$Y" "$N" "$*"; }
info() { printf '  %s-%s %s\n' "$D" "$N" "$*"; }
die() {
  printf '\n%s✘ %s%s\n' "$R" "$*" "$N" >&2
  exit 1
}

usage() {
  sed -n '2,/^set -euo/p' "$0" | sed '$d' | sed 's/^# \{0,1\}//'
  exit "${1:-0}"
}

# --- arguments ---------------------------------------------------------------
CMD=${1:-}
[ -n "$CMD" ] || usage 1
shift
DEMO=hello-nkp
WITH_GUARDRAILS=false
YES=false
while [ $# -gt 0 ]; do
  case "$1" in
    --demo) DEMO=${2:?--demo needs a name}; shift 2 ;;
    --demo=*) DEMO=${1#--demo=}; shift ;;
    --guardrails) WITH_GUARDRAILS=true; shift ;;
    --yes | -y) YES=true; shift ;;
    -h | --help) usage 0 ;;
    *) die "unknown option: $1 (see scripts/demo.sh --help)" ;;
  esac
done

DEMO_FLUX="$ROOT/platform/gitops/flux/$DEMO.yaml"
GUARDRAILS_FLUX="$ROOT/platform/gitops/flux/guardrails.yaml"
GATEKEEPER_FLUX="$ROOT/platform/gitops/flux/guardrails-gatekeeper.yaml"
DEV_OVERLAY="$ROOT/demos/$DEMO/deploy/overlays/dev/kustomization.yaml"

case "$CMD" in
  -h | --help | help) usage 0 ;;
  check | up | guardrails | status | sync | open | down) ;;
  *) die "unknown command: $CMD (see scripts/demo.sh --help)" ;;
esac

[ -f "$DEMO_FLUX" ] || die "no demo '$DEMO': $DEMO_FLUX not found"
command -v kubectl >/dev/null || die "kubectl not found: install it and set the context of your NKP cluster"
command -v curl >/dev/null || die "curl not found"

# Repository and image, read from the files Flux will use.
REPO_URL=$(sed -n 's#^  url: \(https://github.com/[^ ]*\)$#\1#p' "$DEMO_FLUX" | head -n1)
REPO=${REPO_URL#https://github.com/}
IMAGE=$(sed -n 's/^ *newName: *//p' "$DEV_OVERLAY" | head -n1)
DIGEST=$(sed -n 's/^ *digest: *//p' "$DEV_OVERLAY" | head -n1)

# --- cluster facts -----------------------------------------------------------
# namespace of the first deployment with this name, empty if none
deploy_ns() {
  kubectl get deploy -A --field-selector "metadata.name=$1" \
    -o jsonpath='{range .items[*]}{.metadata.namespace}{"\n"}{end}' 2>/dev/null | head -n1
}
has_crd() { kubectl get crd "$1" >/dev/null 2>&1; }
ns_exists() { kubectl get ns "$1" >/dev/null 2>&1; }

repo_is_public() {
  [ "$(curl -s -o /dev/null -w '%{http_code}' "https://github.com/$REPO")" = 200 ]
}
token_can_read_repo() {
  [ -n "${GITHUB_TOKEN:-}" ] &&
    [ "$(curl -s -o /dev/null -w '%{http_code}' -H "Authorization: Bearer $GITHUB_TOKEN" \
      "https://api.github.com/repos/$REPO")" = 200 ]
}
# anonymous pull of the dev image manifest, exactly what the cluster will do
image_is_public() {
  local path=${IMAGE#ghcr.io/} token
  case "$IMAGE" in ghcr.io/*) ;; *) return 0 ;; esac # other registries: not checked
  token=$(curl -fsS "https://ghcr.io/token?scope=repository:$path:pull" 2>/dev/null |
    sed -n 's/.*"token":"\([^"]*\)".*/\1/p') || return 1
  [ -n "$token" ] || return 1
  curl -fsS -o /dev/null -I -H "Authorization: Bearer $token" \
    -H 'Accept: application/vnd.oci.image.index.v1+json, application/vnd.oci.image.manifest.v1+json, application/vnd.docker.distribution.manifest.list.v2+json, application/vnd.docker.distribution.manifest.v2+json' \
    "https://ghcr.io/v2/$path/manifests/$DIGEST" 2>/dev/null
}

need_cluster() {
  local ctx
  ctx=$(kubectl config current-context 2>/dev/null) || die "no kubectl context: point kubectl at your NKP cluster (kubeconfig)"
  kubectl get ns default >/dev/null 2>&1 ||
    die "cannot reach the cluster of context '$ctx' (VPN up? kubeconfig expired?)"
  ok "cluster reachable, context ${B}$ctx${N}"
}

# --- check -------------------------------------------------------------------
# Sets FLUX_NS, HAS_HELM, HAS_GATEKEEPER, REPO_PUBLIC, IMAGE_PUBLIC for the other commands.
FLUX_NS='' HAS_HELM=false HAS_GATEKEEPER=false REPO_PUBLIC=false IMAGE_PUBLIC=false
inspect() {
  step "Cluster"
  need_cluster
  if ns_exists kommander || ns_exists kommander-flux; then
    ok "NKP cluster managed by Kommander: deploying from the NKP UI (Projects -> CD, guide path A) may also be possible"
  else
    info "no Kommander found: plain Kubernetes, NKP Starter or a managed cluster. Path B works"
  fi

  step "GitOps (Flux)"
  FLUX_NS=$(deploy_ns kustomize-controller)
  if [ -n "$FLUX_NS" ] && [ -n "$(deploy_ns source-controller)" ]; then
    local img
    img=$(kubectl -n "$FLUX_NS" get deploy kustomize-controller -o jsonpath='{.spec.template.spec.containers[0].image}')
    ok "Flux found in namespace $FLUX_NS (${img##*/})"
    if kubectl -n "$FLUX_NS" get deploy kustomize-controller -o jsonpath='{.spec.template.spec.containers[0].args}' |
      grep -qE -- '--no-cross-namespace-refs=true|--default-service-account'; then
      info "Flux runs with multi-tenancy lockdown: fine, the demo names its own service account"
    fi
    if [ -n "$(deploy_ns helm-controller)" ]; then HAS_HELM=true; fi
  else
    FLUX_NS=''
    warn "no Flux: 'up' installs Flux $FLUX_VERSION in namespace flux-system"
    HAS_HELM=true # it comes with the install
  fi

  step "Admission guardrails (optional, level 3)"
  if has_crd constrainttemplates.templates.gatekeeper.sh; then
    HAS_GATEKEEPER=true
    ok "Gatekeeper found"
  else
    info "no Gatekeeper: '--guardrails' installs it (NKP Pro/Ultimate ship it as a platform application)"
  fi
  if has_crd imagevalidatingpolicies.policies.kyverno.io; then
    if kubectl -n kyverno get helmreleases.helm.toolkit.fluxcd.io kyverno >/dev/null 2>&1; then
      ok "Kyverno found (installed by these guardrails)"
    else
      warn "Kyverno already installed by something else: '--guardrails' would install a second one"
    fi
  else
    info "no Kyverno: '--guardrails' installs it (Helm chart pinned in platform/policies/kyverno/install)"
  fi
  if [ "$HAS_HELM" = false ]; then
    warn "Flux has no helm-controller: '--guardrails' cannot install Kyverno"
  fi

  step "Source and images"
  if repo_is_public; then
    REPO_PUBLIC=true
    ok "repository $REPO is public"
  elif token_can_read_repo; then
    ok "repository $REPO is private, GITHUB_TOKEN can read it"
  elif [ -n "${GITHUB_TOKEN:-}" ]; then
    warn "repository $REPO is private and GITHUB_TOKEN cannot read it (scope: Contents read-only on this repo)"
  else
    warn "repository $REPO is private: export GITHUB_TOKEN=<fine-grained PAT, Contents: read-only>"
  fi
  if [ -z "$DIGEST" ]; then
    warn "no image built for $DEMO yet (overlay says not-built-yet): run the demo's workflow on main first"
  elif image_is_public; then
    IMAGE_PUBLIC=true
    ok "image $IMAGE is public"
  else
    warn "image $IMAGE is private: make the GHCR package public (Package settings -> Change visibility)"
    info "without it the app needs GITHUB_TOKEN (with read:packages) and the guardrails cannot verify signatures"
  fi
  info "the cluster also needs egress to github.com and ghcr.io (+ rekor.sigstore.dev and tuf-repo-cdn.sigstore.dev for the guardrails)"
}

# --- building blocks ---------------------------------------------------------
ensure_flux() {
  [ -z "$FLUX_NS" ] || return 0
  step "Installing Flux $FLUX_VERSION"
  kubectl apply --server-side --force-conflicts \
    -f "https://github.com/fluxcd/flux2/releases/download/$FLUX_VERSION/install.yaml" >/dev/null
  kubectl -n flux-system wait deploy --all --for=condition=Available --timeout=5m >/dev/null
  FLUX_NS=flux-system
  ok "Flux running in flux-system"
}

# Credentials Flux needs to read a private repository. No-op for public ones.
git_credentials() { # <namespace>
  [ "$REPO_PUBLIC" = false ] || return 0
  [ -n "${GITHUB_TOKEN:-}" ] || die "repository $REPO is private: export GITHUB_TOKEN=<fine-grained PAT, Contents: read-only> and run again"
  printf '%s' "$GITHUB_TOKEN" |
    kubectl -n "$1" create secret generic github-readonly --from-literal=username=git \
      --from-file=password=/dev/stdin --dry-run=client -o yaml | kubectl apply -f - >/dev/null
  kubectl -n "$1" patch gitrepository nutanix-coral-demos --type merge \
    -p '{"spec":{"secretRef":{"name":"github-readonly"}}}' >/dev/null
  ok "read-only Git credential in $1"
}

# Pull secret for private GHCR packages. No-op for public ones.
pull_credentials() {
  [ "$IMAGE_PUBLIC" = false ] || return 0
  if [ -z "${GITHUB_TOKEN:-}" ]; then
    warn "image is private and there is no GITHUB_TOKEN: pods will stay in ImagePullBackOff"
    return 0
  fi
  local auth env
  auth=$(printf 'token:%s' "$GITHUB_TOKEN" | base64 | tr -d '\n')
  for env in $ENVS; do
    printf '{"auths":{"ghcr.io":{"auth":"%s"}}}' "$auth" |
      kubectl -n "$DEMO-$env" create secret generic ghcr-pull --type=kubernetes.io/dockerconfigjson \
        --from-file=.dockerconfigjson=/dev/stdin --dry-run=client -o yaml | kubectl apply -f - >/dev/null
    kubectl -n "$DEMO-$env" patch serviceaccount default \
      -p '{"imagePullSecrets":[{"name":"ghcr-pull"}]}' >/dev/null
    # pods created before the patch never get the secret: let them be recreated
    kubectl -n "$DEMO-$env" delete pod -l "app.kubernetes.io/name=$DEMO" --ignore-not-found --wait=false >/dev/null
  done
  ok "GHCR pull secret in the $DEMO namespaces (token needs read:packages)"
}

# Print the Namespace document named $2 from the multi-document file $1.
namespace_doc() {
  awk -v want="$2" '
    function flush() { if (isns && name == want) printf "%s", doc; doc = ""; isns = 0; name = "" }
    /^---/ { flush(); next }
    { doc = doc $0 "\n" }
    /^kind: Namespace$/ { isns = 1 }
    /^  name: / && name == "" { name = $2 }
    END { flush() }
  ' "$1"
}

# The guardrails pick the environment from namespace labels. `up` sets them;
# NKP Projects create the namespaces themselves, so label those in place.
label_namespaces() {
  local env ns labelled=0
  for env in $ENVS; do
    ns="$DEMO-$env"
    if ns_exists "$ns"; then
      namespace_doc "$DEMO_FLUX" "$ns" | kubectl apply --server-side --force-conflicts -f - >/dev/null
      labelled=$((labelled + 1))
    fi
  done
  if [ "$labelled" -eq 0 ]; then
    warn "no $DEMO-<env> namespace yet: run 'up', or create the NKP Projects first, then run this again"
  else
    ok "environment and Pod Security labels on $labelled $DEMO namespace(s)"
  fi
}

# Wait until Flux has handled our reconcile request ($4) on an object, then for Ready.
wait_reconciled() { # <namespace> <kind> <name> <token> <timeout-seconds>
  local i=0 handled
  while [ "$i" -lt "$5" ]; do
    handled=$(kubectl -n "$1" get "$2" "$3" -o jsonpath='{.status.lastHandledReconcileAt}' 2>/dev/null || true)
    [ "$handled" = "$4" ] && break
    sleep 2
    i=$((i + 2))
  done
  kubectl -n "$1" wait "$2/$3" --for=condition=Ready --timeout="$(($5 > i ? $5 - i : 1))s" >/dev/null 2>&1
}

# Explain why a Flux object is not Ready.
why_not_ready() { # <namespace> <kind> <name>
  local msg
  msg=$(kubectl -n "$1" get "$2" "$3" -o jsonpath='{.status.conditions[?(@.type=="Ready")].message}' 2>/dev/null || true)
  warn "$2/$3 not Ready: ${msg:-no status yet}"
}

wait_ready() { # <namespace> <timeout> <kustomization>...
  local ns=$1 timeout=$2 ks failed=0
  shift 2
  for ks in "$@"; do
    if kubectl -n "$ns" wait "kustomizations.kustomize.toolkit.fluxcd.io/$ks" --for=condition=Ready --timeout="$timeout" >/dev/null 2>&1; then
      ok "$ks"
    else
      why_not_ready "$ns" kustomizations.kustomize.toolkit.fluxcd.io "$ks"
      failed=1
    fi
  done
  return "$failed"
}

demo_kustomizations() {
  local env
  for env in $ENVS; do printf '%s-%s ' "$DEMO" "$env"; done
}

# --- commands ----------------------------------------------------------------
cmd_check() {
  inspect
  printf '\n%sNext:%s scripts/demo.sh up%s\n' "$B" "$N" "$([ "$HAS_GATEKEEPER" = true ] && echo ' --guardrails' || echo ' [--guardrails]')"
}

cmd_up() {
  inspect
  [ -n "$DIGEST" ] || die "nothing to deploy yet: run the '$DEMO' workflow on main first"
  if [ "$REPO_PUBLIC" = false ] && ! token_can_read_repo; then
    die "Flux cannot read $REPO: export GITHUB_TOKEN=<fine-grained PAT, Contents: read-only on this repo> and run again"
  fi
  ensure_flux

  step "Deploying $DEMO (dev, staging, prod)"
  kubectl apply -f "$DEMO_FLUX" >/dev/null
  ok "namespaces, GitOps source and one Flux Kustomization per environment"
  git_credentials "$GITOPS_NS"
  pull_credentials

  if [ "$WITH_GUARDRAILS" = true ]; then install_guardrails; fi

  step "Waiting for Flux to deliver (first sync takes 1-3 min)"
  reconcile_now >/dev/null
  # shellcheck disable=SC2046 # word splitting intended
  if ! wait_ready "$GITOPS_NS" 5m $(demo_kustomizations); then
    die "not everything is Ready yet: run 'scripts/demo.sh status' in a minute, or see the guide's troubleshooting"
  fi
  # give the load balancer a moment to hand out the IPs
  local i=0 env waiting
  while [ "$i" -lt 30 ]; do
    waiting=0
    for env in $ENVS; do
      if [ "$(env_url "$DEMO-$env")" = pending ]; then waiting=1; fi
    done
    if [ "$waiting" -eq 0 ]; then break; fi
    sleep 2
    i=$((i + 2))
  done
  cmd_status
  printf '\n%sNext:%s open the URLs above in a browser (no URL? scripts/demo.sh open)\n' "$B" "$N"
}

install_guardrails() {
  [ "$HAS_HELM" = true ] || die "the guardrails need Flux's helm-controller to install Kyverno"
  [ -n "$DIGEST" ] || die "build and sign an image first: the guardrails verify its signature"
  if [ "$IMAGE_PUBLIC" = false ]; then
    die "image $IMAGE is private: Kyverno could not verify signatures and prod would reject every image. Make the GHCR package public, or follow platform/policies/README.md"
  fi
  if [ "$REPO_PUBLIC" = false ] && ! token_can_read_repo; then
    die "Flux cannot read $REPO: export GITHUB_TOKEN=<fine-grained PAT, Contents: read-only> and run again"
  fi
  ensure_flux

  step "Installing the admission guardrails (G5)"
  label_namespaces
  kubectl apply -f "$GUARDRAILS_FLUX" >/dev/null
  if [ "$HAS_GATEKEEPER" = false ]; then
    kubectl apply -f "$GATEKEEPER_FLUX" >/dev/null
    ok "Gatekeeper (this cluster had none)"
  fi
  ok "Kyverno, Gatekeeper constraints and the signature policy, dev dryrun / staging warn / prod deny"
  git_credentials "$PLATFORM_NS"

  local token
  token=$(date +%s)
  kubectl -n "$PLATFORM_NS" annotate gitrepository nutanix-coral-demos --overwrite \
    "reconcile.fluxcd.io/requestedAt=$token" >/dev/null
  local list="guardrails-gatekeeper-templates guardrails-gatekeeper-constraints guardrails-kyverno-install guardrails-kyverno-policies"
  if [ "$HAS_GATEKEEPER" = false ]; then list="guardrails-gatekeeper-install $list"; fi
  # shellcheck disable=SC2086 # word splitting intended
  if ! wait_ready "$PLATFORM_NS" 10m $list; then
    die "guardrails not Ready: kubectl -n $PLATFORM_NS get kustomizations,helmreleases -A"
  fi
}

cmd_guardrails() {
  inspect
  install_guardrails
  printf '\n%sTry it:%s bash platform/policies/demo/admission-check.sh platform/policies/demo/latest-pod.yaml\n' "$B" "$N"
}

# Ask Flux to pull and apply now, in the namespaces this demo can live in
# (ours, or the NKP Project namespaces when it was deployed from the UI).
reconcile_now() {
  local token ns env obj
  token=$(date +%s)
  for ns in "$GITOPS_NS" $(for env in $ENVS; do printf '%s-%s ' "$DEMO" "$env"; done); do
    ns_exists "$ns" || continue
    for obj in $(kubectl -n "$ns" get gitrepositories.source.toolkit.fluxcd.io,kustomizations.kustomize.toolkit.fluxcd.io -o name 2>/dev/null); do
      case "$ns/$obj" in
        "$GITOPS_NS"/kustomization*) case "$obj" in */"$DEMO"-*) ;; *) continue ;; esac ;;
      esac
      kubectl -n "$ns" annotate "$obj" --overwrite "reconcile.fluxcd.io/requestedAt=$token" >/dev/null
      printf '%s %s %s\n' "$ns" "$obj" "$token"
    done
  done
}

cmd_sync() {
  need_cluster
  step "Pulling Git now"
  local requested ns obj token kind failed=0
  requested=$(reconcile_now)
  [ -n "$requested" ] || die "no Flux objects for $DEMO: run 'scripts/demo.sh up' (or create the NKP Projects) first"
  # sources first, so the Kustomizations apply the new revision
  for kind in gitrepositor kustomization; do
    while read -r ns obj token; do
      case "$obj" in *"$kind"*) ;; *) continue ;; esac
      if wait_reconciled "$ns" "${obj%%/*}" "${obj#*/}" "$token" 120; then
        ok "$ns ${obj#*/}"
      else
        why_not_ready "$ns" "${obj%%/*}" "${obj#*/}"
        failed=1
      fi
    done <<EOF
$requested
EOF
  done
  cmd_status
  return "$failed"
}

cmd_status() {
  need_cluster
  step "$DEMO environments"
  printf '  %s%-9s %-7s %-14s %-14s %-6s %-10s %s%s\n' "$B" ENV SYNCED "GIT REVISION" "IMAGE DIGEST" PODS GUARDRAIL URL "$N"
  local env ns ready rev image digest want have mode url pending=0 guarded=false
  if has_crd constrainttemplates.templates.gatekeeper.sh && has_crd imagevalidatingpolicies.policies.kyverno.io; then
    guarded=true
  fi
  for env in $ENVS; do
    ns="$DEMO-$env"
    ready=$(kubectl -n "$GITOPS_NS" get kustomizations.kustomize.toolkit.fluxcd.io "$ns" \
      -o jsonpath='{.status.conditions[?(@.type=="Ready")].status}' 2>/dev/null || true)
    rev=$(kubectl -n "$GITOPS_NS" get kustomizations.kustomize.toolkit.fluxcd.io "$ns" \
      -o jsonpath='{.status.lastAppliedRevision}' 2>/dev/null || true)
    if [ -z "$ready" ]; then # deployed by an NKP Project instead?
      ready=$(kubectl -n "$ns" get kustomizations.kustomize.toolkit.fluxcd.io \
        -o jsonpath='{.items[0].status.conditions[?(@.type=="Ready")].status}' 2>/dev/null || true)
      rev=$(kubectl -n "$ns" get kustomizations.kustomize.toolkit.fluxcd.io \
        -o jsonpath='{.items[0].status.lastAppliedRevision}' 2>/dev/null || true)
    fi
    image=$(kubectl -n "$ns" get deploy "$DEMO" -o jsonpath='{.spec.template.spec.containers[0].image}' 2>/dev/null || true)
    digest=${image##*@sha256:}
    [ "$digest" != "$image" ] || digest=''
    want=$(kubectl -n "$ns" get deploy "$DEMO" -o jsonpath='{.spec.replicas}' 2>/dev/null || true)
    have=$(kubectl -n "$ns" get deploy "$DEMO" -o jsonpath='{.status.readyReplicas}' 2>/dev/null || true)
    mode=''
    if [ "$guarded" = true ]; then
      mode=$(kubectl get ns "$ns" -o jsonpath='{.metadata.labels.demos\.nutanix\.com/environment}' 2>/dev/null || true)
    fi
    case "$env" in dev) mode=${mode:+dryrun} ;; staging) mode=${mode:+warn} ;; prod) mode=${mode:+deny} ;; esac
    rev=${rev#*sha1:}
    url=$(env_url "$ns")
    case "$url" in pending) pending=1 ;; esac
    printf '  %-9s %-7s %-14s %-14s %-6s %-10s %s\n' "$env" "${ready:--}" "${rev:0:12}" "${digest:0:12}" \
      "${want:+${have:-0}/$want}" "${mode:-off}" "${url:--}"
  done
  if [ "$pending" -eq 1 ]; then
    info "URL pending: no load balancer IP (yet). Wait a few seconds, or use 'scripts/demo.sh open'"
  fi
  if [ "$guarded" = false ]; then
    info "guardrails not installed: 'scripts/demo.sh guardrails' (only needed for act 5)"
  fi
}

# http://<load balancer IP or name> of the demo Service, "pending" while it has
# none, empty when there is no LoadBalancer Service.
env_url() { # <namespace>
  local type addr
  type=$(kubectl -n "$1" get svc "$DEMO" -o jsonpath='{.spec.type}' 2>/dev/null || true)
  [ "$type" = LoadBalancer ] || return 0
  addr=$(kubectl -n "$1" get svc "$DEMO" \
    -o jsonpath='{.status.loadBalancer.ingress[0].ip}{.status.loadBalancer.ingress[0].hostname}' 2>/dev/null || true)
  if [ -n "$addr" ]; then printf 'http://%s' "$addr"; else printf 'pending'; fi
}

cmd_open() {
  need_cluster
  step "Port-forwarding (Ctrl-C to stop)"
  local env port=$FIRST_PORT pids=''
  for env in $ENVS; do
    kubectl -n "$DEMO-$env" get svc "$DEMO" >/dev/null 2>&1 || die "$DEMO-$env has no service yet: run 'scripts/demo.sh up' first"
    kubectl -n "$DEMO-$env" port-forward "svc/$DEMO" "$port:80" >/dev/null 2>&1 &
    pids="$pids $!"
    sleep 1
    if kill -0 "$!" 2>/dev/null; then
      ok "$env      http://localhost:$port"
    else
      warn "$env: port $port is busy (another 'open' still running?)"
    fi
    port=$((port + 1))
  done
  # shellcheck disable=SC2064 # expand the pids now
  trap "kill $pids 2>/dev/null; exit 0" INT TERM
  wait
}

cmd_down() {
  need_cluster
  local what="$DEMO (dev, staging, prod)"
  [ "$WITH_GUARDRAILS" = false ] || what="$what and the admission guardrails"
  if [ "$YES" = false ]; then
    local answer=''
    printf '\nRemove %s from context %s? [y/N] ' "$what" "$(kubectl config current-context)"
    read -r answer || true
    case "$answer" in y | Y | yes) ;; *) die "nothing removed" ;; esac
  fi

  step "Removing $DEMO"
  local env ns ks
  for env in $ENVS; do
    ks="$DEMO-$env"
    # Flux prunes what it applied before the Kustomization goes away
    kubectl -n "$GITOPS_NS" delete kustomizations.kustomize.toolkit.fluxcd.io "$ks" \
      --ignore-not-found --wait --timeout=3m >/dev/null 2>&1 || warn "could not delete Kustomization $ks"
  done
  for env in $ENVS; do
    ns="$DEMO-$env"
    ns_exists "$ns" || continue
    if kubectl get ns "$ns" -o jsonpath='{.metadata.labels}{.metadata.ownerReferences}' | grep -q kommander; then
      warn "$ns belongs to an NKP Project: delete the Project in the NKP UI"
    else
      kubectl delete ns "$ns" --wait=false >/dev/null
      ok "namespace $ns"
    fi
  done
  if ns_exists "$GITOPS_NS" &&
    [ -z "$(kubectl -n "$GITOPS_NS" get kustomizations.kustomize.toolkit.fluxcd.io -o name 2>/dev/null)" ]; then
    kubectl delete ns "$GITOPS_NS" --wait=false >/dev/null
    ok "namespace $GITOPS_NS (no demo left)"
  fi

  if [ "$WITH_GUARDRAILS" = true ]; then
    step "Removing the guardrails"
    # policies before the engines that serve them
    for ks in guardrails-kyverno-policies guardrails-gatekeeper-constraints guardrails-gatekeeper-templates \
      guardrails-kyverno-install guardrails-gatekeeper-install; do
      kubectl -n "$PLATFORM_NS" delete kustomizations.kustomize.toolkit.fluxcd.io "$ks" \
        --ignore-not-found --wait --timeout=5m >/dev/null 2>&1 || warn "could not delete Kustomization $ks"
    done
    kubectl delete ns "$PLATFORM_NS" --ignore-not-found --wait=false >/dev/null
    kubectl delete clusterrolebinding demos-guardrails-reconciler --ignore-not-found >/dev/null
    ok "Kyverno, policies and constraints (Gatekeeper stays if NKP provides it)"
  fi
  info "Flux stays installed"
}

case "$CMD" in
  check) cmd_check ;;
  up) cmd_up ;;
  guardrails) cmd_guardrails ;;
  status) cmd_status ;;
  sync) cmd_sync ;;
  open) cmd_open ;;
  down) cmd_down ;;
esac

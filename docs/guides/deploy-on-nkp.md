# Deploy a demo on any NKP cluster

> **Status: ready for validation.** Path B was built to work on any NKP
> edition and any Kubernetes cluster. The edition table below still has to
> be confirmed on real clusters.

Three paths, same result: `hello-nkp` in `dev`, `staging` and `prod`, kept in
sync with Git by Flux. The pipeline and the promotion flow stay the same.
Only the component that applies the manifests changes.

| Path | For | You need |
|---|---|---|
| **A · NKP UI (Projects → CD)** | Showing the product: NKP Ultimate's own GitOps | NKP with Projects (Kommander) |
| **B · One command** | Anyone, any NKP edition (Starter, Pro, Ultimate) | `kubectl` + this repo |
| **C · No Flux on the cluster** | Clusters without Flux | Same as B: the script installs Flux |

Pick **one** path per cluster: A and B would both apply the same namespaces.

## Before you start (all paths)

- A laptop with `kubectl`, `curl` and a copy of this repository (`git clone`,
  or *Code → Download ZIP* on GitHub). macOS works as is. On Windows, use WSL or Git Bash.
- `kubectl` pointing at the NKP **workload** cluster, with cluster-admin. On
  NKP: Kommander UI → Clusters → the cluster → *Download kubeconfig*.
- Egress from the cluster to `github.com` and `ghcr.io`. The guardrails also need
  `rekor.sigstore.dev` and `tuf-repo-cdn.sigstore.dev`.
- No GitHub credential: the repository and the demo images are public.
  (Running from a **private fork**? `export GITHUB_TOKEN=<fine-grained PAT, Contents: read-only>`
  and the script adds the credential for Flux.)

```bash
scripts/demo.sh check   # tells you what the cluster has and what is missing
```

## Path B · one command (recommended)

```bash
scripts/demo.sh up --guardrails   # ~5 min: Flux (if missing), the demo, Kyverno + Gatekeeper policies
scripts/demo.sh status            # one URL per environment: open them in a browser
```

Each environment's Service is a **LoadBalancer**: on NKP it gets an IP on the
lab network (MetalLB, configured when the cluster is created), so anyone on
that network or VPN opens the URL directly. On a cluster without a load
balancer the URL stays `pending`: then `scripts/demo.sh open` port-forwards
dev, staging and prod to `localhost:8081`, `8082` and `8083`.

Without `--guardrails` you get the demo without act 5. You can add the
guardrails later with `scripts/demo.sh guardrails`.

What `up` does, in order:

1. Checks the cluster, Flux, Gatekeeper, Kyverno, and whether the repository and image can be read.
2. Installs Flux (pinned version) **only if the cluster has none**. NKP's own Flux is reused.
3. Applies [`platform/gitops/flux/hello-nkp.yaml`](../../platform/gitops/flux/hello-nkp.yaml):
   - the three namespaces, labelled for the guardrails and for Pod Security
   - a service account that is `admin` in those namespaces only
   - one Flux `Kustomization` per environment
4. Adds a read-only Git credential, only for a private fork (`GITHUB_TOKEN`).
5. With `--guardrails`, applies [`guardrails.yaml`](../../platform/gitops/flux/guardrails.yaml),
   plus Gatekeeper itself when the cluster has none.
6. Asks Flux to sync now and waits until every environment is `Ready`.

## Path A · NKP UI (Projects → Continuous Deployment)

Each environment is an NKP **Project**, whose CD source points at its overlay.
UI labels can change slightly between NKP versions, but the concepts stay the same.

For each of `dev`, `staging`, `prod`:

1. Kommander UI → your **Workspace** → **Projects** → **Create Project**.
   - Name `hello-nkp-<env>`, namespace **`hello-nkp-<env>`** (exactly this name: the overlay uses it).
   - Placement: the workload cluster for the demo.
2. In the project → **Continuous Deployment (CD)** → **Add GitOps Source**:
   - Repository `https://github.com/thiagocoral/nutanix-coral-demos`, branch `main`
   - Path `demos/hello-nkp/deploy/overlays/<env>`
   - No Git secret needed (public repository). For a private fork: username `git`, a read-only token as password.

Then, from the laptop:

```bash
scripts/demo.sh guardrails   # labels the Project namespaces and installs the guardrails (act 5)
scripts/demo.sh status       # the three environments at a glance, with their URLs
```

`guardrails` labels the namespaces that the Projects created, so each one gets
the right mode: dev `dryrun`, staging `warn`, prod `deny`.

## Path C · cluster without Flux

Same commands as path B. `up` sees there is no Flux and installs it in
`flux-system`, at the version pinned in the script (`FLUX_VERSION`).

## During the demo

| Moment | Command |
|---|---|
| Before starting | `scripts/demo.sh status`: every environment `True`, pods ready |
| Show the three environments | The URLs from `scripts/demo.sh status` (or `scripts/demo.sh open` without a load balancer) |
| After merging a release (act 3) or a promotion PR (act 4) | `scripts/demo.sh sync`: Flux pulls now instead of within its 1-5 min interval |
| Act 5 | `bash platform/policies/demo/admission-check.sh platform/policies/demo/latest-pod.yaml` |

## Clean up

```bash
scripts/demo.sh down                # the demo (path B). Path A: delete the Projects in the UI
scripts/demo.sh down --guardrails   # also Kyverno and the policies
```

Flux stays installed, and so does Gatekeeper when NKP provides it.

## What each NKP edition brings

`scripts/demo.sh check` reports what a cluster actually has. Fill this table
from real clusters (✅ found, ❌ absent, ? not checked yet):

| | Starter | Pro | Ultimate | Notes |
|---|---|---|---|---|
| Flux preinstalled | ? | ? | ✅ | Validated on a lab cluster in M0. Missing → the script installs it |
| Gatekeeper | ? | ? | ? | Platform application. Missing → `--guardrails` installs it |
| Projects + CD in the UI (path A) | ? | ? | ? | Higher editions only, according to the older DKP docs |
| Flux multi-tenancy lockdown | ? | ? | ? | Handled: the demo names its own service account |

## Troubleshooting

| Symptom | Fix |
|---|---|
| `check`: repository is private | You are on a private fork: `export GITHUB_TOKEN=...` (Contents: read-only) and run again |
| `up` stops at "Waiting for Flux" | `scripts/demo.sh status`, then `kubectl -n demos-gitops describe kustomization hello-nkp-dev`. Common causes: no egress to `github.com`, or a wrong token |
| Pods `ImagePullBackOff` | The cluster cannot reach `ghcr.io`, or the image package is private (forks) |
| Guardrails: the **signed** image is rejected in prod | Kyverno cannot reach Sigstore (`rekor.sigstore.dev`, `tuf-repo-cdn.sigstore.dev`) or GHCR |
| Path A: guardrails do nothing | Namespaces not labelled: run `scripts/demo.sh guardrails` again after creating the Projects |
| Path A: CD source error on the namespace | The Project namespace must be exactly `hello-nkp-<env>` |
| URL stays `pending` | The cluster has no load balancer, or its IP pool is used up: `kubectl -n hello-nkp-dev describe svc hello-nkp`. Meanwhile, `scripts/demo.sh open` |
| URL does not open from the laptop | The load balancer IP pool must be reachable from your network or VPN |
| `open`: "address already in use" | A previous `open` is still running: stop it (Ctrl-C) or close that terminal |

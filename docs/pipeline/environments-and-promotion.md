# Environments and promotion

Every demo ships with three environments, each one a Kustomize overlay:

```text
demos/<demo>/deploy/
├── base/                    # Deployment, Service, NetworkPolicy (hardened)
└── overlays/
    ├── dev/kustomization.yaml       # namespace <app>-dev,     1 replica
    ├── staging/kustomization.yaml   # namespace <app>-staging, 1 replica
    └── prod/kustomization.yaml      # namespace <app>-prod,    2 replicas
```

The only thing that changes between environments during a release is the
**image digest** pinned in each overlay. Same artifact, verified once,
moving forward.

## Flow

![GitOps delivery: CI never touches the cluster](../images/gitops-flow.svg)

Step by step:

```mermaid
sequenceDiagram
  autonumber
  actor Dev as Developer
  participant GH as GitHub
  participant CI as devsecops.yml
  participant Reg as Registry
  participant Flux as Flux on NKP
  Dev->>GH: Pull request
  GH->>CI: Lint, tests, G1-G3 (no push)
  Dev->>GH: Merge to main
  GH->>CI: Full pipeline
  CI->>Reg: Push signed image + SBOM
  CI->>GH: Commit digest to overlays/dev
  Flux->>GH: Pull, reconcile dev
  Dev->>GH: Run "promote" (dev to staging)
  GH->>GH: Verify signature, open PR on overlays/staging
  Dev->>GH: Review + merge PR (four-eyes)
  Flux->>GH: Pull, reconcile staging
  Note over Dev,Flux: Same for staging to prod
```

## Promotion

Run **Actions → promote → Run workflow** with the demo name, `from` and `to`:

```bash
gh workflow run promote.yml -f demo=hello-nkp -f from=dev -f to=staging
```

The workflow:

1. Reads the digest pinned in the source overlay.
2. **Verifies the Cosign signature**. Only artifacts signed by
   `devsecops.yml` in this repository are promoted.
3. Opens a PR changing only the target overlay's digest.

Merging that PR is the deployment. Its review is the approval record.

## Cluster topology options

| Option | When | Mapping |
|---|---|---|
| **One cluster, three namespaces** | Demos, HPOC, labs | Overlay namespaces `<app>-dev/staging/prod` |
| **Workspaces per stage** | Customer reference (architecture doc) | Non-prod workspace (dev/staging projects) and prod workspace with stricter policies (Gatekeeper `deny`, Istio STRICT) |

Both use the same overlays: in NKP, each environment is a **Project** whose
Continuous Deployment source points at its overlay path.

## Deploying on NKP

One command, on any NKP edition (Starter, Pro, Ultimate) or any Kubernetes cluster:

```bash
scripts/demo.sh up --guardrails   # Flux if missing, dev/staging/prod, admission guardrails
scripts/demo.sh open              # localhost:8081 (dev), 8082 (staging), 8083 (prod)
```

The [deploy guide](../guides/deploy-on-nkp.md) covers the three paths:
**A** NKP UI (Projects → Continuous Deployment), **B** the script, **C** clusters without Flux.

For a quick test without GitOps:

```bash
kubectl create namespace hello-nkp-dev
kubectl apply -k demos/hello-nkp/deploy/overlays/dev
kubectl -n hello-nkp-dev port-forward svc/hello-nkp 8080:80
```

## Private forks and packages

This repository and its images are public, so the cluster needs no credential.
In a private fork, `scripts/demo.sh` adds the Git credential from `GITHUB_TOKEN`.
GHCR packages inherit the fork's visibility: either make the package public
(*Package settings → Change visibility*), which is the simplest option for
demos, or create a pull secret in each namespace:

```bash
kubectl -n hello-nkp-dev create secret docker-registry ghcr-pull \
  --docker-server=ghcr.io --docker-username=<user> --docker-password=<PAT read:packages>
kubectl -n hello-nkp-dev patch serviceaccount default \
  -p '{"imagePullSecrets":[{"name":"ghcr-pull"}]}'
```
